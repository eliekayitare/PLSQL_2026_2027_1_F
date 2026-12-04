-- ============================================================================
-- FILE: 06_views_and_ai_user.sql
-- PROJECT: Verified Property and Broker Registry (INSY 8311)
-- AUTHOR: Ineza Ange Promise (ID: 29803)
-- PURPOSE: Analytical views for the 5 proposal questions + public search view
-- ============================================================================

-- Q1: Top towns by average sale price
CREATE OR REPLACE VIEW VW_Q1_TOWN_AVG_PRICES AS
SELECT l.town,
       l.county,
       COUNT(s.sale_id) AS total_sales,
       ROUND(AVG(s.sale_price), 2) AS avg_sale_price,
       ROUND(MEDIAN(s.sale_price), 2) AS median_sale_price,
       MAX(s.sale_price) AS max_sale_price
  FROM SALES_HISTORY s
  JOIN PROPERTIES p ON s.property_id = p.property_id
  JOIN LOCATIONS l  ON p.location_id = l.location_id
 GROUP BY l.town, l.county
 ORDER BY avg_sale_price DESC;

-- Q2: Month-by-month property price trends
CREATE OR REPLACE VIEW VW_Q2_MONTHLY_PRICE_TRENDS AS
SELECT TRUNC(s.sale_date, 'MM') AS sale_month,
       TO_CHAR(s.sale_date, 'YYYY-MM') AS year_month,
       l.town,
       p.type_code,
       pt.type_name,
       COUNT(s.sale_id) AS sales_volume,
       ROUND(AVG(s.sale_price), 2) AS avg_price
  FROM SALES_HISTORY s
  JOIN PROPERTIES p      ON s.property_id = p.property_id
  JOIN LOCATIONS l       ON p.location_id = l.location_id
  JOIN PROPERTY_TYPES pt ON p.type_code = pt.type_code
 GROUP BY TRUNC(s.sale_date, 'MM'), TO_CHAR(s.sale_date, 'YYYY-MM'), l.town, p.type_code, pt.type_name
 ORDER BY sale_month ASC;

-- Q3: Sales volume and market share by property type
CREATE OR REPLACE VIEW VW_Q3_PROPERTY_TYPE_VOLUME AS
SELECT pt.type_code,
       pt.type_name,
       COUNT(s.sale_id) AS total_sales,
       ROUND(COUNT(s.sale_id) * 100.0 / NULLIF(SUM(COUNT(s.sale_id)) OVER (), 0), 2) AS market_share_pct,
       ROUND(AVG(s.sale_price), 2) AS avg_price
  FROM SALES_HISTORY s
  JOIN PROPERTIES p      ON s.property_id = p.property_id
  JOIN PROPERTY_TYPES pt ON p.type_code = pt.type_code
 GROUP BY pt.type_code, pt.type_name
 ORDER BY total_sales DESC;

-- Q4: Broker risk & complaint summary
CREATE OR REPLACE VIEW VW_Q4_BROKER_RISK_SUMMARY AS
SELECT b.broker_id,
       u.full_name AS broker_name,
       b.agency_name,
       b.license_number,
       b.verification_status,
       b.upheld_complaints,
       COUNT(DISTINCT c.complaint_id) AS total_complaints,
       COUNT(DISTINCT CASE WHEN l.fraud_flag = 'Y' THEN l.listing_id END) AS suspicious_listings
  FROM BROKERS b
  JOIN APP_USERS u   ON b.user_id = u.user_id
  LEFT JOIN COMPLAINTS c ON b.broker_id = c.broker_id
  LEFT JOIN LISTINGS l   ON b.broker_id = l.broker_id
 GROUP BY b.broker_id, u.full_name, b.agency_name, b.license_number, b.verification_status, b.upheld_complaints
 ORDER BY b.upheld_complaints DESC, suspicious_listings DESC;

-- Q5: Towns with the most new-build sales
CREATE OR REPLACE VIEW VW_Q5_NEW_BUILD_BY_TOWN AS
SELECT l.town,
       l.county,
       COUNT(s.sale_id) AS new_build_sales,
       ROUND(AVG(s.sale_price), 2) AS avg_new_build_price
  FROM SALES_HISTORY s
  JOIN PROPERTIES p ON s.property_id = p.property_id
  JOIN LOCATIONS l  ON p.location_id = l.location_id
 WHERE p.is_new_build = 'Y'
 GROUP BY l.town, l.county
 ORDER BY new_build_sales DESC;

-- Public Verified Listings View (Only active, visible listings)
CREATE OR REPLACE VIEW VW_PUBLIC_VERIFIED_LISTINGS AS
SELECT l.listing_id,
       p.property_id,
       p.paon || ' ' || NVL(p.street, '') AS address,
       loc.postcode,
       loc.town,
       pt.type_name AS property_type,
       l.asking_price,
       b.agency_name,
       u.full_name AS broker_name,
       b.verification_status AS broker_status,
       l.fraud_flag
  FROM LISTINGS l
  JOIN PROPERTIES p      ON l.property_id = p.property_id
  JOIN LOCATIONS loc     ON p.location_id = loc.location_id
  JOIN PROPERTY_TYPES pt ON p.type_code = pt.type_code
  JOIN BROKERS b         ON l.broker_id = b.broker_id
  JOIN APP_USERS u       ON b.user_id = u.user_id
 WHERE l.is_visible = 'Y'
   AND l.listing_status = 'ACTIVE';