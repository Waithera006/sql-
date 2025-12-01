-- ====================================================
-- E-COMMERCE DATABASE MANAGEMENT SYSTEM (SQLite)
-- ====================================================
-- Notes:
--  - Uses INTEGER PRIMARY KEY AUTOINCREMENT
--  - Uses TEXT for string columns
--  - Uses REAL for decimal/numeric columns
--  - Replaces ENUM with CHECK constraints where appropriate
--  - Removes stored procedures and functions (emulated with SQL snippets / views)
--  - Adds triggers to keep computed columns and stock consistent
-- ====================================================

PRAGMA foreign_keys = ON;

-- ============================================
-- 1. SCHEMA
-- ============================================

-- Customers table
CREATE TABLE Customers (
    customer_id INTEGER PRIMARY KEY AUTOINCREMENT,
    first_name TEXT NOT NULL,
    last_name TEXT NOT NULL,
    email TEXT UNIQUE NOT NULL,
    phone TEXT,
    address TEXT,
    city TEXT,
    state TEXT,
    zip_code TEXT,
    country TEXT,
    registration_date TEXT DEFAULT (datetime('now')),
    last_login TEXT
);

CREATE INDEX idx_customers_email ON Customers(email);
CREATE INDEX idx_customers_name ON Customers(last_name, first_name);

-- Products table
CREATE TABLE Products (
    product_id INTEGER PRIMARY KEY AUTOINCREMENT,
    product_name TEXT NOT NULL,
    description TEXT,
    category TEXT NOT NULL,
    subcategory TEXT,
    price REAL NOT NULL CHECK (price >= 0),
    stock_quantity INTEGER NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
    sku TEXT UNIQUE,
    brand TEXT,
    rating REAL DEFAULT 0.00,
    created_date TEXT DEFAULT (datetime('now')),
    last_updated TEXT DEFAULT (datetime('now'))
);

CREATE INDEX idx_products_category ON Products(category);
CREATE INDEX idx_products_price ON Products(price);
CREATE INDEX idx_products_stock ON Products(stock_quantity);

-- Orders table
CREATE TABLE Orders (
    order_id INTEGER PRIMARY KEY AUTOINCREMENT,
    customer_id INTEGER NOT NULL,
    order_date TEXT DEFAULT (datetime('now')),
    order_status TEXT NOT NULL DEFAULT 'pending' CHECK (order_status IN ('pending','processing','shipped','delivered','cancelled')),
    shipping_address TEXT,
    shipping_city TEXT,
    shipping_state TEXT,
    shipping_zip TEXT,
    shipping_country TEXT,
    shipping_cost REAL DEFAULT 0.00,
    tax_amount REAL DEFAULT 0.00,
    order_notes TEXT,
    FOREIGN KEY (customer_id) REFERENCES Customers(customer_id) ON DELETE CASCADE
);

CREATE INDEX idx_orders_order_date ON Orders(order_date);
CREATE INDEX idx_orders_customer_order ON Orders(customer_id, order_date);
CREATE INDEX idx_orders_status ON Orders(order_status);

-- Order_Items table
-- total_price column stored and maintained by triggers (SQLite generated columns are not used for max compatibility)
CREATE TABLE Order_Items (
    order_item_id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price REAL NOT NULL CHECK (unit_price >= 0),
    discount REAL DEFAULT 0.00 CHECK (discount >= 0),
    total_price REAL DEFAULT 0.00 CHECK (total_price >= 0),
    FOREIGN KEY (order_id) REFERENCES Orders(order_id) ON DELETE CASCADE,
    FOREIGN KEY (product_id) REFERENCES Products(product_id) ON DELETE RESTRICT
);

CREATE INDEX idx_order_items_order_product ON Order_Items(order_id, product_id);
CREATE INDEX idx_order_items_product_order ON Order_Items(product_id, order_id);
CREATE INDEX idx_order_items_price ON Order_Items(unit_price, discount);

-- Transactions table
CREATE TABLE Transactions (
    transaction_id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id INTEGER NOT NULL UNIQUE,
    payment_method TEXT NOT NULL CHECK (payment_method IN ('credit_card','debit_card','paypal','bank_transfer','cash_on_delivery')),
    payment_status TEXT NOT NULL DEFAULT 'pending' CHECK (payment_status IN ('pending','completed','failed','refunded')),
    transaction_date TEXT DEFAULT (datetime('now')),
    amount REAL NOT NULL CHECK (amount >= 0),
    currency TEXT DEFAULT 'USD',
    gateway_response TEXT,
    FOREIGN KEY (order_id) REFERENCES Orders(order_id) ON DELETE CASCADE
);

CREATE INDEX idx_transactions_date ON Transactions(transaction_date);
CREATE INDEX idx_transactions_payment_status ON Transactions(payment_status);
CREATE INDEX idx_transactions_order_status ON Transactions(order_id, payment_status);

-- ============================================
-- 2. TRIGGERS FOR DATA INTEGRITY & COMPUTED FIELDS
-- ============================================

-- BEFORE INSERT on Order_Items: ensure sufficient stock for the product; abort if insufficient
CREATE TRIGGER trg_order_items_before_insert
BEFORE INSERT ON Order_Items
FOR EACH ROW
BEGIN
    -- Check that product exists
    SELECT CASE
        WHEN (SELECT product_id FROM Products WHERE product_id = NEW.product_id) IS NULL
        THEN RAISE(ABORT, 'Insert failed: product does not exist')
    END;

    -- Check stock
    SELECT CASE
        WHEN (SELECT stock_quantity FROM Products WHERE product_id = NEW.product_id) IS NULL
             OR (SELECT stock_quantity FROM Products WHERE product_id = NEW.product_id) < NEW.quantity
        THEN RAISE(ABORT, 'Insert failed: insufficient stock')
    END;
END;

-- AFTER INSERT on Order_Items: compute total_price and decrement product stock
CREATE TRIGGER trg_order_items_after_insert
AFTER INSERT ON Order_Items
FOR EACH ROW
BEGIN
    -- compute and set total_price = quantity * (unit_price - discount)
    UPDATE Order_Items
    SET total_price = ROUND(NEW.quantity * (NEW.unit_price - NEW.discount), 2)
    WHERE order_item_id = NEW.order_item_id;

    -- decrement stock
    UPDATE Products
    SET stock_quantity = stock_quantity - NEW.quantity,
        last_updated = datetime('now')
    WHERE product_id = NEW.product_id;
END;

-- AFTER UPDATE on Order_Items: adjust total_price and update product stock if quantity changed
CREATE TRIGGER trg_order_items_after_update
AFTER UPDATE ON Order_Items
FOR EACH ROW
BEGIN
    -- recompute total_price
    UPDATE Order_Items
    SET total_price = ROUND(NEW.quantity * (NEW.unit_price - NEW.discount), 2)
    WHERE order_item_id = NEW.order_item_id;

    -- If quantity changed, adjust stock (new - old). Positive delta means reduce stock more.
    -- We'll compute delta = NEW.quantity - OLD.quantity
    UPDATE Products
    SET stock_quantity = stock_quantity - (NEW.quantity - OLD.quantity),
        last_updated = datetime('now')
    WHERE product_id = NEW.product_id;
END;

-- AFTER DELETE on Order_Items: restore stock
CREATE TRIGGER trg_order_items_after_delete
AFTER DELETE ON Order_Items
FOR EACH ROW
BEGIN
    UPDATE Products
    SET stock_quantity = stock_quantity + OLD.quantity,
        last_updated = datetime('now')
    WHERE product_id = OLD.product_id;
END;

-- AFTER INSERT on Order_Items: update product rating (simulated random-ish rating)
CREATE TRIGGER trg_update_product_rating_after_insert
AFTER INSERT ON Order_Items
FOR EACH ROW
BEGIN
    -- Generate a pseudo-random rating between 3.50 and 5.00:
    -- (abs(random()) % 151) gives 0..150, divide by 100 -> 0.00..1.50, +3.5 -> 3.5..5.0
    UPDATE Products
    SET rating = ROUND((abs(random()) % 151) / 100.0 + 3.5, 2),
        last_updated = datetime('now')
    WHERE product_id = NEW.product_id;
END;

-- ============================================
-- 3. SAMPLE DATA INSERTION
-- ============================================
-- (IDs will AUTOINCREMENT correctly in SQLite)

-- Customers (12 rows)
INSERT INTO Customers (first_name, last_name, email, phone, address, city, state, zip_code, country) VALUES
('John','Smith','john.smith@email.com','555-0101','123 Main St','New York','NY','10001','USA'),
('Emily','Johnson','emily.j@email.com','555-0102','456 Oak Ave','Los Angeles','CA','90001','USA'),
('Michael','Brown','michael.b@email.com','555-0103','789 Pine Rd','Chicago','IL','60601','USA'),
('Sarah','Davis','sarah.d@email.com','555-0104','321 Elm St','Houston','TX','77001','USA'),
('David','Wilson','david.w@email.com','555-0105','654 Maple Dr','Phoenix','AZ','85001','USA'),
('Jessica','Miller','jessica.m@email.com','555-0106','987 Birch Ln','Philadelphia','PA','19019','USA'),
('Robert','Taylor','robert.t@email.com','555-0107','147 Cedar Ct','San Antonio','TX','78201','USA'),
('Jennifer','Anderson','jennifer.a@email.com','555-0108','258 Spruce Way','San Diego','CA','92101','USA'),
('William','Thomas','william.t@email.com','555-0109','369 Willow Blvd','Dallas','TX','75201','USA'),
('Elizabeth','Jackson','elizabeth.j@email.com','555-0110','741 Aspen Pl','San Jose','CA','95101','USA'),
('James','White','james.white@email.com','555-0111','852 Redwood Rd','Austin','TX','73301','USA'),
('Maria','Harris','maria.h@email.com','555-0112','963 Sequoia St','Jacksonville','FL','32099','USA');

-- Products (20 rows)
INSERT INTO Products (product_name, description, category, subcategory, price, stock_quantity, sku, brand) VALUES
('iPhone 15 Pro','Latest iPhone with advanced camera','Electronics','Smartphones',999.99,50,'IP15PRO-001','Apple'),
('Samsung Galaxy S24','Android flagship smartphone','Electronics','Smartphones',899.99,75,'SGS24-001','Samsung'),
('MacBook Air M2','Lightweight laptop with Apple Silicon','Electronics','Laptops',1199.99,30,'MBAM2-001','Apple'),
('Dell XPS 13','Premium Windows ultrabook','Electronics','Laptops',999.99,40,'DXP13-001','Dell'),
('Sony WH-1000XM5','Noise cancelling headphones','Electronics','Audio',349.99,100,'SONYWH5-001','Sony'),
('Nike Air Max 270','Comfortable running shoes','Fashion','Shoes',149.99,200,'NIKEAM270-001','Nike'),
('Levi''s 501 Jeans','Classic straight fit jeans','Fashion','Clothing',79.99,150,'LEVIS501-001','Levi''s'),
('Instant Pot Duo','7-in-1 pressure cooker','Home & Kitchen','Appliances',89.99,80,'INSTPOT-001','Instant Pot'),
('Kindle Paperwhite','Waterproof e-reader','Electronics','E-Readers',139.99,60,'KINDLEPW-001','Amazon'),
('Nintendo Switch OLED','Gaming console with OLED screen','Electronics','Gaming',349.99,45,'NSWOLED-001','Nintendo'),
('KitchenAid Stand Mixer','Professional grade mixer','Home & Kitchen','Appliances',429.99,25,'KITCHMIX-001','KitchenAid'),
('Harry Potter Complete Set','All 7 books in box set','Books','Fiction',129.99,100,'HPSET-001','Bloomsbury'),
('YETI Rambler 26oz','Insulated stainless steel bottle','Sports','Outdoor',39.99,200,'YETIRAM-001','YETI'),
('The North Face Jacket','Waterproof winter jacket','Fashion','Outerwear',199.99,75,'TNFJACK-001','The North Face'),
('PlayStation 5','Next-gen gaming console','Electronics','Gaming',499.99,35,'PS5-001','Sony'),
('Dyson V15 Detect','Cordless vacuum cleaner','Home & Kitchen','Appliances',749.99,40,'DYSONV15-001','Dyson'),
('Canon EOS R6','Mirrorless digital camera','Electronics','Cameras',2499.99,20,'CANONR6-001','Canon'),
('Adidas Ultraboost 22','Running shoes with Boost technology','Fashion','Shoes',179.99,120,'ADIDUB22-001','Adidas'),
('Breville Barista Express','Espresso machine with grinder','Home & Kitchen','Appliances',699.99,30,'BREVBAR-001','Breville'),
('Apple Watch Series 9','Smartwatch with health features','Electronics','Wearables',399.99,90,'AWS9-001','Apple');

-- Orders (8 rows)
INSERT INTO Orders (customer_id, order_status, shipping_address, shipping_city, shipping_state, shipping_zip, shipping_country, shipping_cost, tax_amount) VALUES
(1,'delivered','123 Main St','New York','NY','10001','USA',9.99,79.99),
(2,'shipped','456 Oak Ave','Los Angeles','CA','90001','USA',12.99,65.99),
(3,'processing','789 Pine Rd','Chicago','IL','60601','USA',8.99,42.50),
(4,'pending','321 Elm St','Houston','TX','77001','USA',10.99,33.75),
(5,'delivered','654 Maple Dr','Phoenix','AZ','85001','USA',14.99,105.25),
(6,'processing','987 Birch Ln','Philadelphia','PA','19019','USA',11.99,88.50),
(7,'shipped','147 Cedar Ct','San Antonio','TX','78201','USA',9.99,56.75),
(8,'delivered','258 Spruce Way','San Diego','CA','92101','USA',15.99,120.25);

-- Order_Items (16 rows)
-- Note: triggers will update stock and calculate total_price on insert
INSERT INTO Order_Items (order_id, product_id, quantity, unit_price, discount) VALUES
(1,1,1,999.99,50.00),
(1,5,1,349.99,0.00),
(2,3,1,1199.99,100.00),
(2,20,1,399.99,0.00),
(3,6,2,149.99,10.00),
(3,7,1,79.99,0.00),
(4,8,1,89.99,5.00),
(4,12,1,129.99,0.00),
(5,15,1,499.99,0.00),
(5,16,1,749.99,75.00),
(6,10,1,349.99,0.00),
(6,18,1,179.99,0.00),
(7,2,1,899.99,0.00),
(7,4,1,999.99,0.00),
(8,11,1,429.99,30.00),
(8,19,1,699.99,0.00);

-- Transactions (8 rows)
INSERT INTO Transactions (order_id, payment_method, payment_status, amount, currency, gateway_response) VALUES
(1,'credit_card','completed',1379.96,'USD','Transaction successful'),
(2,'paypal','completed',1657.97,'USD','Payment confirmed'),
(3,'debit_card','completed',408.86,'USD','Approved'),
(4,'credit_card','pending',265.72,'USD','Pending authorization'),
(5,'paypal','completed',1335.22,'USD','Payment successful'),
(6,'credit_card','completed',649.97,'USD','Approved'),
(7,'bank_transfer','completed',1899.98,'USD','Transfer received'),
(8,'credit_card','completed',1220.97,'USD','Transaction successful');

-- ============================================
-- 4. VIEWS (SQLite)
-- ============================================

-- Order summary view
CREATE VIEW IF NOT EXISTS OrderSummary AS
SELECT 
    o.order_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    c.email AS customer_email,
    date(o.order_date) AS order_date,
    o.order_status,
    COUNT(oi.order_item_id) AS total_items,
    SUM(oi.quantity) AS total_quantity,
    ROUND(SUM(oi.total_price),2) AS subtotal,
    o.shipping_cost,
    o.tax_amount,
    ROUND(COALESCE(SUM(oi.total_price),0) + COALESCE(o.shipping_cost,0) + COALESCE(o.tax_amount,0),2) AS order_total,
    t.payment_method,
    t.payment_status,
    t.transaction_date
FROM Orders o
LEFT JOIN Customers c ON o.customer_id = c.customer_id
LEFT JOIN Order_Items oi ON o.order_id = oi.order_id
LEFT JOIN Transactions t ON o.order_id = t.order_id
GROUP BY o.order_id;

-- Product performance view
CREATE VIEW IF NOT EXISTS ProductPerformance AS
SELECT
    p.product_id,
    p.product_name,
    p.category,
    p.brand,
    p.price,
    p.stock_quantity,
    COALESCE(SUM(oi.quantity),0) AS total_sold,
    ROUND(COALESCE(SUM(oi.total_price),0),2) AS total_revenue,
    ROUND(COALESCE(AVG(oi.quantity),0),2) AS avg_order_quantity
FROM Products p
LEFT JOIN Order_Items oi ON p.product_id = oi.product_id
GROUP BY p.product_id;

-- Customer purchase history view
CREATE VIEW IF NOT EXISTS CustomerPurchaseHistory AS
SELECT
    c.customer_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    c.email,
    c.registration_date,
    COUNT(DISTINCT o.order_id) AS total_orders,
    COUNT(DISTINCT oi.product_id) AS unique_products_purchased,
    COALESCE(SUM(oi.quantity),0) AS total_items_purchased,
    ROUND(COALESCE(SUM(oi.total_price),0),2) AS total_spent,
    MAX(o.order_date) AS last_order_date,
    ROUND(COALESCE(AVG(oi.total_price),0),2) AS avg_order_value
FROM Customers c
LEFT JOIN Orders o ON c.customer_id = o.customer_id
LEFT JOIN Order_Items oi ON o.order_id = oi.order_id
LEFT JOIN Transactions t ON o.order_id = t.order_id AND t.payment_status = 'completed'
GROUP BY c.customer_id;

-- LTV view (emulates CalculateCustomerLTV function)
CREATE VIEW IF NOT EXISTS CustomerLTV AS
SELECT
    c.customer_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    ROUND(COALESCE(SUM(oi.total_price),0),2) AS lifetime_value
FROM Customers c
LEFT JOIN Orders o ON c.customer_id = o.customer_id
LEFT JOIN Order_Items oi ON o.order_id = oi.order_id
LEFT JOIN Transactions t ON o.order_id = t.order_id AND t.payment_status = 'completed'
GROUP BY c.customer_id;

-- ============================================
-- 5. QUERIES (SQLite-adjusted)
-- ============================================

-- Query 1: Fetch all customers who have placed an order
-- (Run as needed)
-- SELECT * FROM (SELECT customer_id, customer_name, lifetime_value FROM CustomerLTV WHERE lifetime_value > 0) ORDER BY lifetime_value DESC;

-- Query 2: Top 5 most purchased products
-- Example:
-- SELECT product_id, product_name, category, total_sold, total_revenue FROM ProductPerformance ORDER BY total_sold DESC LIMIT 5;

-- Query 3: Monthly revenue (uses strftime)
-- Example:
-- SELECT strftime('%Y-%m', o.order_date) AS month,
--        ROUND(SUM(oi.total_price),2) AS product_revenue,
--        ROUND(SUM(o.shipping_cost),2) AS shipping_revenue,
--        ROUND(SUM(o.tax_amount),2) AS tax_collected,
--        ROUND(SUM(oi.total_price + COALESCE(o.shipping_cost,0) + COALESCE(o.tax_amount,0)),2) AS total_revenue,
--        COUNT(DISTINCT o.order_id) AS total_orders
-- FROM Orders o
-- JOIN Order_Items oi ON o.order_id = oi.order_id
-- JOIN Transactions t ON o.order_id = t.order_id
-- WHERE t.payment_status = 'completed'
-- GROUP BY month
-- ORDER BY month DESC;

-- Query 4: Customers with no purchases
-- SELECT c.customer_id, c.first_name || ' ' || c.last_name AS full_name, c.email FROM Customers c LEFT JOIN Orders o ON c.customer_id = o.customer_id WHERE o.order_id IS NULL ORDER BY c.registration_date DESC;

-- Query 5: Display order details including items and totals
-- (Run as needed; using OrderSummary view is recommended)
-- SELECT * FROM OrderSummary ORDER BY order_date DESC;

-- ============================================
-- 6. REPORTS (examples)
-- ============================================

-- Monthly Revenue Report (example)
-- Use the commented Query 3 above.

-- Category-wise Sales Distribution (example)
-- SELECT category,
--        COUNT(DISTINCT order_id) AS order_count,
--        SUM(quantity) AS total_quantity_sold,
--        ROUND(SUM(total_price),2) AS total_revenue,
--        ROUND(SUM(total_price) * 100.0 / (SELECT SUM(total_price) FROM Order_Items), 2) AS revenue_percentage
-- FROM Order_Items oi JOIN Products p ON oi.product_id = p.product_id
-- GROUP BY category
-- ORDER BY total_revenue DESC;

-- Top Customers Report (example)
-- SELECT c.customer_id, c.first_name || ' ' || c.last_name AS customer_name,
--        ROUND(SUM(oi.total_price),2) AS total_spent,
--        COUNT(DISTINCT o.order_id) AS total_orders,
--        CAST((julianday('now') - julianday(MAX(o.order_date))) AS INTEGER) AS days_since_last_order
-- FROM Customers c
-- JOIN Orders o ON c.customer_id = o.customer_id
-- JOIN Order_Items oi ON o.order_id = oi.order_id
-- JOIN Transactions t ON o.order_id = t.order_id
-- WHERE t.payment_status = 'completed'
-- GROUP BY c.customer_id
-- ORDER BY total_spent DESC
-- LIMIT 10;

-- Inventory Status Report (example)
-- SELECT p.product_id, p.product_name, p.category, p.brand, p.price, p.stock_quantity,
--        COALESCE(SUM(oi.quantity),0) AS total_sold,
--        CASE
--            WHEN p.stock_quantity = 0 THEN 'Out of Stock'
--            WHEN p.stock_quantity <= 10 THEN 'Low Stock'
--            WHEN p.stock_quantity <= 50 THEN 'Medium Stock'
--            ELSE 'High Stock'
--        END AS stock_status
-- FROM Products p
-- LEFT JOIN Order_Items oi ON p.product_id = oi.product_id
-- GROUP BY p.product_id
-- ORDER BY p.stock_quantity ASC, total_sold DESC;

-- ============================================
-- 7. UTILITY: EMULATING "PlaceNewOrder" (since SQLite has no stored procedures)
-- ============================================
-- Below is a usage pattern (SQL snippet) you can run atomically to place a single-product order.
-- Replace the placeholder values (?:) or substitute them before execution.
-- Note: execute these statements in a transaction block (BEGIN; ... COMMIT;) in your application code or sqlite3 session.

-- Example parameters:
--   p_customer_id = 9
--   p_product_id  = 13
--   p_quantity    = 3
--   p_shipping_cost = 12.99
--   p_payment_method = 'credit_card'

-- BEGIN TRANSACTION;

-- 1) Check stock (the triggers already prevent inserts if insufficient, but checking here gives a nicer message in app code)
-- SELECT stock_quantity FROM Products WHERE product_id = 13;

-- 2) Create order
-- INSERT INTO Orders (customer_id, shipping_cost, order_status) VALUES (9, 12.99, 'pending');
-- SELECT last_insert_rowid() AS new_order_id; -- capture this in your app (e.g., new_order_id = X)

-- 3) Insert order item (this will compute total_price and decrement stock via triggers)
-- INSERT INTO Order_Items (order_id, product_id, quantity, unit_price, discount)
-- SELECT X, product_id, 3, price, 0.00 FROM Products WHERE product_id = 13;
-- (Replace X with the value returned by last_insert_rowid())

-- 4) Compute subtotal and tax then create transaction
-- SELECT ROUND(SUM(total_price),2) AS subtotal FROM Order_Items WHERE order_id = X;
-- -- Suppose subtotal is S
-- -- Insert transaction using computed S:
-- INSERT INTO Transactions (order_id, payment_method, payment_status, amount)
-- VALUES (X, 'credit_card', 'completed', (SELECT ROUND(SUM(total_price),2) FROM Order_Items WHERE order_id = X) + 12.99 + ROUND((SELECT SUM(total_price) FROM Order_Items WHERE order_id = X) * 0.08,2) );

-- 5) Update order status and tax_amount
-- UPDATE Orders
-- SET order_status = 'processing',
--     tax_amount = ROUND((SELECT SUM(total_price) FROM Order_Items WHERE order_id = X) * 0.08, 2)
-- WHERE order_id = X;

-- COMMIT;

-- (Wrap steps 2-5 in an application transaction or run manually inside BEGIN/COMMIT)

-- ============================================
-- 8. DATA INTEGRITY CHECKS (examples)
-- ============================================

-- Orders without customers
-- SELECT COUNT(*) FROM Orders o LEFT JOIN Customers c ON o.customer_id = c.customer_id WHERE c.customer_id IS NULL;

-- Order items without valid products
-- SELECT COUNT(*) FROM Order_Items oi LEFT JOIN Products p ON oi.product_id = p.product_id WHERE p.product_id IS NULL;

-- Transactions without valid orders
-- SELECT COUNT(*) FROM Transactions t LEFT JOIN Orders o ON t.order_id = o.order_id WHERE o.order_id IS NULL;

-- Products with negative stock (should be 0)
-- SELECT COUNT(*) FROM Products WHERE stock_quantity < 0;

-- Orders without transaction records
-- SELECT COUNT(*) FROM Orders o LEFT JOIN Transactions t ON o.order_id = t.order_id WHERE t.transaction_id IS NULL;

-- ============================================
-- End of SQLite-compatible E-Commerce DB script
-- ============================================
