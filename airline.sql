-- ===================================================
-- FLIGHT MANAGEMENT SYSTEM (SQLite)
-- ===================================================
PRAGMA foreign_keys = ON;

-- ============================================
-- 0. CLEANUP (comment out in production)
-- ============================================
-- DROP TABLE IF EXISTS FlightDelays;
-- DROP TABLE IF EXISTS CrewAssignments;
-- DROP TABLE IF EXISTS CrewMembers;
-- DROP TABLE IF EXISTS Bookings;
-- DROP TABLE IF EXISTS Passengers;
-- DROP TABLE IF EXISTS Flights;
-- DROP TABLE IF EXISTS Aircrafts;
-- DROP TABLE IF EXISTS Airports;
-- DROP TABLE IF EXISTS Airlines;

-- ============================================
-- 1. SCHEMA
-- ============================================

-- Airlines
CREATE TABLE IF NOT EXISTS Airlines (
  airline_id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  country TEXT
);

-- Airports
CREATE TABLE IF NOT EXISTS Airports (
  airport_id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  city TEXT NOT NULL,
  country TEXT NOT NULL,
  iata_code TEXT NOT NULL UNIQUE -- e.g., JFK, LAX
);

CREATE INDEX IF NOT EXISTS idx_airports_iata ON Airports(iata_code);

-- Aircrafts
CREATE TABLE IF NOT EXISTS Aircrafts (
  aircraft_id INTEGER PRIMARY KEY AUTOINCREMENT,
  model TEXT NOT NULL,
  capacity INTEGER NOT NULL CHECK (capacity > 0),
  airline_id INTEGER,
  registration TEXT UNIQUE,
  FOREIGN KEY (airline_id) REFERENCES Airlines(airline_id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS idx_aircrafts_airline ON Aircrafts(airline_id);

-- Flights
CREATE TABLE IF NOT EXISTS Flights (
  flight_id INTEGER PRIMARY KEY AUTOINCREMENT,
  airline_id INTEGER NOT NULL,
  flight_number TEXT NOT NULL,
  aircraft_id INTEGER,
  origin_airport_id INTEGER NOT NULL,
  dest_airport_id INTEGER NOT NULL,
  scheduled_departure TEXT NOT NULL, -- ISO datetime strings
  scheduled_arrival TEXT NOT NULL,
  actual_departure TEXT,   -- NULL until known
  actual_arrival TEXT,
  status TEXT NOT NULL DEFAULT 'scheduled' CHECK (status IN ('scheduled','departed','arrived','cancelled')),
  FOREIGN KEY (airline_id) REFERENCES Airlines(airline_id) ON DELETE CASCADE,
  FOREIGN KEY (aircraft_id) REFERENCES Aircrafts(aircraft_id) ON DELETE SET NULL,
  FOREIGN KEY (origin_airport_id) REFERENCES Airports(airport_id),
  FOREIGN KEY (dest_airport_id) REFERENCES Airports(airport_id)
);

CREATE INDEX IF NOT EXISTS idx_flights_route ON Flights(origin_airport_id, dest_airport_id);
CREATE INDEX IF NOT EXISTS idx_flights_airline ON Flights(airline_id);
CREATE INDEX IF NOT EXISTS idx_flights_sched ON Flights(scheduled_departure);

-- Passengers
CREATE TABLE IF NOT EXISTS Passengers (
  passenger_id INTEGER PRIMARY KEY AUTOINCREMENT,
  first_name TEXT NOT NULL,
  last_name TEXT NOT NULL,
  date_of_birth TEXT,
  frequent_flyer_id TEXT UNIQUE
);

CREATE INDEX IF NOT EXISTS idx_passengers_name ON Passengers(last_name, first_name);

-- Bookings (tickets)
CREATE TABLE IF NOT EXISTS Bookings (
  booking_id INTEGER PRIMARY KEY AUTOINCREMENT,
  passenger_id INTEGER NOT NULL,
  flight_id INTEGER NOT NULL,
  seat_number TEXT NOT NULL,
  ticket_price REAL NOT NULL CHECK (ticket_price >= 0),
  booking_date TEXT DEFAULT (date('now')),
  booking_status TEXT NOT NULL DEFAULT 'confirmed' CHECK (booking_status IN ('confirmed','cancelled','checked_in')),
  FOREIGN KEY (passenger_id) REFERENCES Passengers(passenger_id) ON DELETE CASCADE,
  FOREIGN KEY (flight_id) REFERENCES Flights(flight_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_bookings_flight ON Bookings(flight_id);
CREATE INDEX IF NOT EXISTS idx_bookings_passenger ON Bookings(passenger_id);

-- Crew members
CREATE TABLE IF NOT EXISTS CrewMembers (
  crew_id INTEGER PRIMARY KEY AUTOINCREMENT,
  first_name TEXT NOT NULL,
  last_name TEXT NOT NULL,
  role TEXT NOT NULL CHECK(role IN ('Pilot','Co-Pilot','Flight Attendant','Engineer','Ground Staff')),
  employee_number TEXT UNIQUE
);

CREATE INDEX IF NOT EXISTS idx_crew_role ON CrewMembers(role);

-- Crew assignments (many-to-many: crew <-> flights)
CREATE TABLE IF NOT EXISTS CrewAssignments (
  assignment_id INTEGER PRIMARY KEY AUTOINCREMENT,
  crew_id INTEGER NOT NULL,
  flight_id INTEGER NOT NULL,
  assigned_role TEXT,
  assigned_on TEXT DEFAULT (datetime('now')),
  FOREIGN KEY (crew_id) REFERENCES CrewMembers(crew_id) ON DELETE CASCADE,
  FOREIGN KEY (flight_id) REFERENCES Flights(flight_id) ON DELETE CASCADE,
  UNIQUE (crew_id, flight_id)
);

CREATE INDEX IF NOT EXISTS idx_assignments_flight ON CrewAssignments(flight_id);

-- Flight delays & cancellations
CREATE TABLE IF NOT EXISTS FlightDelays (
  delay_id INTEGER PRIMARY KEY AUTOINCREMENT,
  flight_id INTEGER NOT NULL,
  delay_reason TEXT NOT NULL, -- e.g., Weather, Maintenance, Air Traffic
  delay_duration_minutes INTEGER NOT NULL CHECK(delay_duration_minutes >= 0),
  reported_at TEXT DEFAULT (datetime('now')),
  FOREIGN KEY (flight_id) REFERENCES Flights(flight_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_delays_flight ON FlightDelays(flight_id);
CREATE INDEX IF NOT EXISTS idx_delays_reason ON FlightDelays(delay_reason);

-- ============================================
-- 2. TRIGGERS & CONSTRAINTS (prevent overbooking, duplicate seats)
-- ============================================

-- Prevent duplicate seat assignment on same flight
CREATE TRIGGER IF NOT EXISTS trg_bookings_unique_seat
BEFORE INSERT ON Bookings
FOR EACH ROW
BEGIN
  SELECT CASE
    WHEN EXISTS(SELECT 1 FROM Bookings b WHERE b.flight_id = NEW.flight_id AND b.seat_number = NEW.seat_number AND b.booking_status <> 'cancelled')
    THEN RAISE(ABORT, 'Seat already taken for this flight')
  END;
END;

-- Prevent overbooking: check capacity of aircraft assigned to the flight
CREATE TRIGGER IF NOT EXISTS trg_bookings_capacity_check
BEFORE INSERT ON Bookings
FOR EACH ROW
BEGIN
  -- get the aircraft capacity for the flight
  SELECT CASE
    WHEN (SELECT Aircrafts.capacity
          FROM Flights JOIN Aircrafts ON Flights.aircraft_id = Aircrafts.aircraft_id
          WHERE Flights.flight_id = NEW.flight_id) IS NULL
    THEN RAISE(ABORT, 'Cannot book: Flight has no aircraft assigned')
  END;

  SELECT CASE
    WHEN (SELECT COUNT(*) FROM Bookings b WHERE b.flight_id = NEW.flight_id AND b.booking_status <> 'cancelled')
         >= (SELECT Aircrafts.capacity
             FROM Flights JOIN Aircrafts ON Flights.aircraft_id = Aircrafts.aircraft_id
             WHERE Flights.flight_id = NEW.flight_id)
    THEN RAISE(ABORT, 'Cannot book: Flight is full')
  END;
END;

-- When a booking is cancelled, no stock to restore but we allow seat reuse (no trigger needed).
-- For audit, could add a BookingHistory table (not implemented here).

-- When Flights actual times are set, optionally we could auto-log delays: we'll provide a view for computing delays.

-- ============================================
-- 3. SAMPLE DATA
-- ============================================

-- Airlines
INSERT INTO Airlines (name, country) VALUES
('GlobalAir','USA'),
('Skyways','UK'),
('Pacifica','Australia');

-- Airports
INSERT INTO Airports (name, city, country, iata_code) VALUES
('John F. Kennedy International','New York','USA','JFK'),
('Los Angeles International','Los Angeles','USA','LAX'),
('London Heathrow','London','United Kingdom','LHR'),
('Sydney Kingsford Smith','Sydney','Australia','SYD'),
('Dubai International','Dubai','UAE','DXB');

-- Aircrafts
INSERT INTO Aircrafts (model, capacity, airline_id, registration) VALUES
('Boeing 737', 180, 1, 'N100GA'),
('Airbus A320', 150, 2, 'G-SKY1'),
('Boeing 777', 300, 1, 'N777GA'),
('Airbus A380', 500, 3, 'VH-PAC');

-- Flights
INSERT INTO Flights (airline_id, flight_number, aircraft_id, origin_airport_id, dest_airport_id, scheduled_departure, scheduled_arrival)
VALUES
(1,'GA100',1, 1, 2, '2025-12-05 08:00:00', '2025-12-05 11:00:00'), -- JFK -> LAX
(1,'GA200',3, 1, 5, '2025-12-06 20:00:00', '2025-12-07 10:00:00'), -- JFK -> DXB
(2,'SW300',2, 3, 1, '2025-12-10 09:00:00', '2025-12-10 12:00:00'), -- LHR -> JFK
(3,'PC400',4, 4, 5, '2025-12-12 14:00:00', '2025-12-12 22:00:00'); -- SYD -> DXB

-- Passengers
INSERT INTO Passengers (first_name, last_name, date_of_birth, frequent_flyer_id) VALUES
('Alice','Wong','1985-03-12','FF1001'),
('Bob','Smith','1979-07-01','FF1002'),
('Carlos','Garcia','1990-11-05',NULL),
('Diana','Khan','1988-06-20','FF1003'),
('Ethan','Lee','1995-01-15',NULL);

-- Crew
INSERT INTO CrewMembers (first_name, last_name, role, employee_number) VALUES
('John','Captain','Pilot','EMP001'),
('Sally','Cooper','Co-Pilot','EMP002'),
('Grace','Hansen','Flight Attendant','EMP003'),
('Omar','Ali','Flight Attendant','EMP004');

-- Crew assignments
INSERT INTO CrewAssignments (crew_id, flight_id, assigned_role) VALUES
(1,1,'Captain'),
(2,1,'Co-Pilot'),
(3,1,'Lead FA'),
(4,1,'FA'),
(1,2,'Captain'),
(2,3,'Co-Pilot');

-- Bookings: sample bookings for flights
INSERT INTO Bookings (passenger_id, flight_id, seat_number, ticket_price) VALUES
(1,1,'12A', 350.00),
(2,1,'12B', 350.00),
(3,1,'14C', 320.00),
(4,2,'2A', 1200.00),
(5,3,'16D', 700.00),
(1,3,'16C', 700.00);

-- FlightDelays: some delays
INSERT INTO FlightDelays (flight_id, delay_reason, delay_duration_minutes) VALUES
(1,'Weather', 45),
(1,'Air Traffic', 15),
(2,'Maintenance', 120),
(3,'Weather', 30);

-- ============================================
-- 4. VIEWS & DERIVED METRICS
-- ============================================

-- View: route (origin -> destination) with flight info
CREATE VIEW IF NOT EXISTS FlightRoute AS
SELECT f.flight_id,
       a1.iata_code AS origin,
       a2.iata_code AS destination,
       f.flight_number,
       f.airline_id,
       f.aircraft_id,
       f.scheduled_departure,
       f.scheduled_arrival,
       f.actual_departure,
       f.actual_arrival
FROM Flights f
JOIN Airports a1 ON f.origin_airport_id = a1.airport_id
JOIN Airports a2 ON f.dest_airport_id = a2.airport_id;

-- View: total delay per flight (sum of delays)
CREATE VIEW IF NOT EXISTS FlightTotalDelay AS
SELECT f.flight_id,
       COALESCE(SUM(fd.delay_duration_minutes),0) AS total_delay_minutes,
       COUNT(fd.delay_id) AS delay_events
FROM Flights f
LEFT JOIN FlightDelays fd ON f.flight_id = fd.flight_id
GROUP BY f.flight_id;

-- View: average delay per route (origin-destination)
CREATE VIEW IF NOT EXISTS AvgDelayPerRoute AS
SELECT
  fr.origin,
  fr.destination,
  ROUND(AVG(ftd.total_delay_minutes),2) AS avg_delay_minutes
FROM FlightRoute fr
LEFT JOIN FlightTotalDelay ftd ON fr.flight_id = ftd.flight_id
GROUP BY fr.origin, fr.destination;

-- View: revenue per flight
CREATE VIEW IF NOT EXISTS RevenuePerFlight AS
SELECT f.flight_id,
       f.flight_number,
       al.name AS airline,
       fr.origin,
       fr.destination,
       COUNT(b.booking_id) AS tickets_sold,
       ROUND(COALESCE(SUM(b.ticket_price),0),2) AS total_revenue
FROM Flights f
LEFT JOIN Bookings b ON f.flight_id = b.flight_id AND b.booking_status <> 'cancelled'
LEFT JOIN FlightRoute fr ON f.flight_id = fr.flight_id
LEFT JOIN Airlines al ON f.airline_id = al.airline_id
GROUP BY f.flight_id;

-- View: seat occupancy (booked seats / capacity)
CREATE VIEW IF NOT EXISTS OccupancyPerFlight AS
SELECT f.flight_id,
       f.flight_number,
       al.name AS airline,
       fr.origin,
       fr.destination,
       (SELECT capacity FROM Aircrafts a WHERE a.aircraft_id = f.aircraft_id) AS capacity,
       COUNT(b.booking_id) AS booked_seats,
       ROUND(CASE WHEN (SELECT capacity FROM Aircrafts a WHERE a.aircraft_id = f.aircraft_id) > 0
                 THEN 100.0 * COUNT(b.booking_id) / (SELECT capacity FROM Aircrafts a WHERE a.aircraft_id = f.aircraft_id)
                 ELSE 0 END,2) AS occupancy_percent
FROM Flights f
LEFT JOIN Bookings b ON f.flight_id = b.flight_id AND b.booking_status <> 'cancelled'
LEFT JOIN FlightRoute fr ON f.flight_id = fr.flight_id
LEFT JOIN Airlines al ON f.airline_id = al.airline_id
GROUP BY f.flight_id;

-- View: top frequent flyers (by number of bookings)
CREATE VIEW IF NOT EXISTS TopFrequentFlyers AS
SELECT p.passenger_id,
       p.first_name || ' ' || p.last_name AS passenger_name,
       COUNT(b.booking_id) AS total_bookings,
       ROUND(COALESCE(SUM(b.ticket_price),0),2) AS total_spent,
       p.frequent_flyer_id
FROM Passengers p
LEFT JOIN Bookings b ON p.passenger_id = b.passenger_id AND b.booking_status <> 'cancelled'
GROUP BY p.passenger_id
ORDER BY total_bookings DESC, total_spent DESC;

-- View: monthly revenue per airline (YYYY-MM)
CREATE VIEW IF NOT EXISTS MonthlyRevenue AS
SELECT al.airline_id,
       al.name AS airline,
       strftime('%Y-%m', b.booking_date) AS month,
       ROUND(COALESCE(SUM(b.ticket_price),0),2) AS revenue
FROM Airlines al
LEFT JOIN Flights f ON al.airline_id = f.airline_id
LEFT JOIN Bookings b ON f.flight_id = b.flight_id AND b.booking_status <> 'cancelled'
GROUP BY al.airline_id, month
ORDER BY month DESC;

-- View: most profitable routes (sum of revenue grouped by origin-dest)
CREATE VIEW IF NOT EXISTS RevenuePerRoute AS
SELECT fr.origin, fr.destination, ROUND(COALESCE(SUM(b.ticket_price),0),2) AS total_revenue
FROM FlightRoute fr
LEFT JOIN Bookings b ON fr.flight_id = b.flight_id AND b.booking_status <> 'cancelled'
GROUP BY fr.origin, fr.destination
ORDER BY total_revenue DESC;

-- ============================================
-- 5. KEY REPORT QUERIES (examples you can run)
-- ============================================

-- Q1: Which flights have the most delays? (ordered by total_delay_minutes desc)
-- SELECT f.flight_id, f.flight_number, ft.total_delay_minutes, ft.delay_events
-- FROM FlightTotalDelay ft JOIN Flights f ON ft.flight_id = f.flight_id
-- ORDER BY ft.total_delay_minutes DESC LIMIT 10;

-- Q2: Average delay per airline
-- SELECT al.name, ROUND(AVG(ft.total_delay_minutes),2) AS avg_delay_minutes
-- FROM Airlines al
-- JOIN Flights f ON al.airline_id = f.airline_id
-- LEFT JOIN FlightTotalDelay ft ON f.flight_id = ft.flight_id
-- GROUP BY al.airline_id
-- ORDER BY avg_delay_minutes DESC;

-- Q3: Most profitable routes
-- SELECT * FROM RevenuePerRoute LIMIT 10;

-- Q4: Top frequent flyers
-- SELECT * FROM TopFrequentFlyers LIMIT 10;

-- Q5: Total revenue per month (across all airlines)
-- SELECT strftime('%Y-%m', booking_date) AS month, ROUND(SUM(ticket_price),2) AS revenue
-- FROM Bookings
-- WHERE booking_status <> 'cancelled'
-- GROUP BY month
-- ORDER BY month DESC;

-- Q6: Seat occupancy percent per flight
-- SELECT * FROM OccupancyPerFlight ORDER BY occupancy_percent DESC;

-- Q7: Average flight delays per route (origin-destination)
-- SELECT * FROM AvgDelayPerRoute ORDER BY avg_delay_minutes DESC;

-- ============================================
-- 6. USAGE PATTERNS & TRANSACTIONAL BOOKING SNIPPET
-- ============================================
-- Because SQLite doesn't support stored procedures, here is the recommended pattern to "place a booking"
-- Wrap these steps in a transaction in your application code to ensure atomicity.

-- Example variables (replace with app-supplied values):
--   :p_passenger_id  (integer)
--   :p_flight_id     (integer)
--   :p_seat_number   (text)
--   :p_ticket_price  (real)

-- BEGIN TRANSACTION;
-- -- 1) Optional: check flight exists and aircraft assigned
-- SELECT aircraft_id, (SELECT capacity FROM Aircrafts a WHERE a.aircraft_id = Flights.aircraft_id) AS capacity
-- FROM Flights WHERE flight_id = :p_flight_id;

-- -- 2) Optional: check available seats (or rely on trigger)
-- SELECT COUNT(*) AS booked FROM Bookings WHERE flight_id = :p_flight_id AND booking_status <> 'cancelled';

-- -- 3) Insert booking (triggers enforce unique seat and capacity)
-- INSERT INTO Bookings (passenger_id, flight_id, seat_number, ticket_price) VALUES (:p_passenger_id, :p_flight_id, :p_seat_number, :p_ticket_price);

-- -- 4) Commit
-- COMMIT;

-- If the insert fails with an error from a trigger, rollback and report to user.

-- ============================================
-- 7. ADDITIONAL ADMIN / ANALYTICS SCRIPTS
-- ============================================

-- Example: Average delay in minutes per route and number of flights contributing
-- SELECT fr.origin, fr.destination, COUNT(fr.flight_id) AS flights_count, ROUND(AVG(ftd.total_delay_minutes),2) AS avg_delay
-- FROM FlightRoute fr
-- JOIN FlightTotalDelay ftd ON fr.flight_id = ftd.flight_id
-- GROUP BY fr.origin, fr.destination
-- ORDER BY avg_delay DESC;

-- Example: Most profitable routes with flight counts
-- SELECT fr.origin, fr.destination, COUNT(DISTINCT fr.flight_id) AS flights_count, ROUND(SUM(b.ticket_price),2) AS total_revenue
-- FROM FlightRoute fr
-- LEFT JOIN Bookings b ON fr.flight_id = b.flight_id AND b.booking_status <> 'cancelled'
-- GROUP BY fr.origin, fr.destination
-- ORDER BY total_revenue DESC;

-- Example: Occupancy and revenue combined
-- SELECT op.flight_id, op.flight_number, op.origin, op.destination, op.capacity, op.booked_seats, op.occupancy_percent, rp.total_revenue
-- FROM OccupancyPerFlight op
-- LEFT JOIN RevenuePerFlight rp ON op.flight_id = rp.flight_id
-- ORDER BY op.occupancy_percent DESC;

-- ============================================
-- 8. DATA INTEGRITY CHECKS (use as needed)
-- ============================================

-- Flights without aircraft assigned
-- SELECT flight_id, flight_number FROM Flights WHERE aircraft_id IS NULL;

-- Overbooked flights (should be none due to trigger)
-- SELECT f.flight_id, f.flight_number, (SELECT COUNT(*) FROM Bookings b WHERE b.flight_id = f.flight_id AND b.booking_status <> 'cancelled') AS booked,
--        (SELECT capacity FROM Aircrafts a WHERE a.aircraft_id = f.aircraft_id) AS capacity
-- FROM Flights f
-- WHERE booked > capacity;

-- Bookings with missing passenger or flight
-- SELECT b.booking_id FROM Bookings b LEFT JOIN Passengers p ON b.passenger_id = p.passenger_id LEFT JOIN Flights f ON b.flight_id = f.flight_id WHERE p.passenger_id IS NULL OR f.flight_id IS NULL;

-- ============================================
-- End of Flight Management System (SQLite)
-- ============================================
