-- 18_question_views.sql |One read-only view per business question.

-- Q1. Which protected species were sighted most in the last year?
-- "Last year" = the 365 days before the most recent sighting in the data (not today's date,
-- because the file ends in Nov 2026 and may not cover every day).
CREATE OR REPLACE VIEW v_q1_top_protected_species AS
SELECT sp.scientific_name, p.category_code, COUNT(*) AS sightings
  FROM sightings s
  JOIN protected_species p ON p.species_id = s.species_id AND p.is_active = 'Y'
  JOIN species sp          ON sp.species_id = s.species_id
 WHERE s.event_date > (SELECT MAX(event_date) - 365 FROM sightings)
 GROUP BY sp.scientific_name, p.category_code;

-- Q2. Which areas have the most alerts? (provinces; UNKNOWN AREA and UNMAPPED stay visible)
CREATE OR REPLACE VIEW v_q2_alerts_by_province AS
SELECT NVL(ar.province, 'UNKNOWN AREA') AS province, COUNT(*) AS alerts
  FROM alerts a
  LEFT JOIN areas ar ON ar.area_id = a.area_id
 GROUP BY NVL(ar.province, 'UNKNOWN AREA');

-- Q3. How many records were rejected, and for what reasons?
CREATE OR REPLACE VIEW v_q3_rejections AS
SELECT rr.rule_code, rr.rule_description, COUNT(rl.reject_id) AS rejected_rows
  FROM rejection_rules rr
  LEFT JOIN rejection_log rl ON rl.rule_code = rr.rule_code
 GROUP BY rr.rule_code, rr.rule_description;

-- Q4. How do sightings change from month to month?
CREATE OR REPLACE VIEW v_q4_monthly_sightings AS
SELECT TRUNC(event_date, 'MM') AS month_start, COUNT(*) AS sightings
  FROM sightings
 GROUP BY TRUNC(event_date, 'MM');

-- Q5. Which alerts are still unresolved?
CREATE OR REPLACE VIEW v_q5_open_alerts AS
SELECT a.alert_id, sp.scientific_name, p.category_code, s.event_date,
       NVL(ar.province, 'UNKNOWN AREA') AS province, a.created_at
  FROM alerts a
  JOIN protected_species p ON p.protected_id = a.protected_id
  JOIN species sp          ON sp.species_id  = p.species_id
  JOIN sightings s         ON s.sighting_id  = a.sighting_id
  LEFT JOIN areas ar       ON ar.area_id     = a.area_id
 WHERE a.alert_status = 'OPEN';

SELECT name, type, line, text FROM user_errors;   -- must be no rows