-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- Views for AI and Reporting
-- ============================================================

-- View 1: Shows the total stock available for each medicine across all pharmacies
CREATE OR REPLACE VIEW v_medicine_stock_summary AS
SELECT m.name AS medicine_name, SUM(i.quantity) AS total_stock_in_rwanda
FROM medicines m
JOIN inventory i ON m.medicine_id = i.medicine_id
GROUP BY m.name;

-- View 2: Shows reservations by pharmacy
CREATE OR REPLACE VIEW v_pharmacy_reservations AS
SELECT p.name AS pharmacy_name, COUNT(r.reservation_id) AS total_reservations
FROM pharmacies p
LEFT JOIN reservations r ON p.pharmacy_id = r.pharmacy_id
GROUP BY p.name;

-- View 3: Shows which medicines are low on stock
CREATE OR REPLACE VIEW v_low_stock_alerts AS
SELECT p.name AS pharmacy_name, m.name AS medicine_name, i.quantity
FROM inventory i
JOIN pharmacies p ON i.pharmacy_id = p.pharmacy_id
JOIN medicines m ON i.medicine_id = m.medicine_id
WHERE i.quantity < 10;

-- View 4: Show available medicines (used for the nearest pharmacy search)
CREATE OR REPLACE VIEW v_available_medicines AS
SELECT p.name AS pharmacy_name, m.name AS medicine_name, i.quantity
FROM pharmacies p
JOIN inventory i ON p.pharmacy_id = i.pharmacy_id
JOIN medicines m ON i.medicine_id = m.medicine_id
WHERE i.quantity > 0;