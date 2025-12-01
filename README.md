Database Management Systems Projects

This repository contains two comprehensive SQL-based projects:

E-Commerce Database Management System

Flight Management System

Both projects focus on relational database design, data management, and analytics for real-world applications.


Flight Management System

Overview

Features

Database Schema

Sample Queries & Reports

Analytics & Insights

Usage

Future Enhancements

License

E-Commerce Database Management System
Overview

This system models a full-featured e-commerce platform, enabling efficient tracking of customers, products, orders, payments, and transaction analytics.

It supports:

Customer management

Product catalog management

Order and transaction processing

Reporting and analytics on sales, revenue, and customer behavior

Features

Customer Management: Track customer details, registration, and purchase history.

Product Management: Track product inventory, categories, pricing, and ratings.

Order Management: Manage orders, items, shipping details, and statuses.

Payment Processing: Track payments and handle multiple payment methods.

Analytics & Reports: Top-selling products, monthly revenue, top customers, and category sales distribution.

Advanced SQL Features: Stored procedures for order placement, functions to calculate customer lifetime value, triggers for product rating updates, and views for reporting.

Database Schema

Key Tables:

Customers – Customer details, registration, and contact info

Products – Product catalog with pricing, stock, and ratings

Orders – Order details, status, shipping, and tax

Order_Items – Individual items per order with price and discount

Transactions – Payment information and status

Views – OrderSummary, ProductPerformance, CustomerPurchaseHistory

Sample Queries & Reports

Customers with orders and total orders

Top 5 purchased products by quantity and revenue

Monthly revenue including shipping and tax

Orders with full details, including payment status

Top customers and category sales distribution

Performance Optimization

Indexes on frequently queried fields like email, category, order_date, and unit_price.

Queries optimized with JOIN, GROUP BY, and COALESCE for analytics.

Stored Procedures, Views & Triggers

Stored Procedures: PlaceNewOrder, GenerateSalesReport

Views: OrderSummary, ProductPerformance, CustomerPurchaseHistory

Triggers: Update product ratings after order insertion

Functions: Calculate customer lifetime value

Flight Management System
Overview

This system models a global airline’s operations, enabling tracking of flights, passengers, crew, tickets, delays, and revenue analytics.

It supports:

Flight scheduling and tracking

Passenger and booking management

Crew assignments

Flight delay and cancellation analysis

Revenue and seat occupancy reporting

Features

Flight Scheduling & Tracking: Store scheduled and actual times for delay analysis.

Passenger & Booking Management: Manage passengers, book flights, assign seats, track ticket prices.

Crew Management: Assign pilots and crew members to flights with defined roles.

Flight Delay Analysis: Log delays, reasons, and durations; calculate average delays per route.

Revenue & Occupancy Reports: Compute revenue, seat occupancy, and identify profitable routes.

Database Schema

Key Tables:

Airlines – Airline information

Airports – Airport details with IATA codes

Aircrafts – Aircraft models, capacity, airline associations

Flights – Flight details, origin, destination, schedule, and actual times

Passengers – Passenger details and frequent flyer IDs

Bookings – Tickets, seat numbers, prices, and booking dates

CrewMembers – Crew member roles and assignments

CrewAssignments – Track crew per flight

FlightDelays – Delay reasons, durations, and reported times

Sample Queries & Reports

Flights with the most delays

Average delay per airline

Most profitable routes

Top frequent flyers

Monthly revenue reports

Seat occupancy per flight

Average delays per route

Usage

Load the SQL scripts into your preferred RDBMS (MySQL, PostgreSQL, or SQLite).

Populate tables with sample data provided in the scripts.

Use stored procedures, views, and queries for analytics.

Modify or extend schemas to suit additional operational requirements.

Future Enhancements

Web interface for live booking, flight tracking, and e-commerce management.

Integration with airline APIs for real-time flight and seat updates.

Advanced analytics using machine learning for demand prediction and customer behavior.

Multi-currency support for e-commerce transactions and airline ticketing.

License

MIT License
