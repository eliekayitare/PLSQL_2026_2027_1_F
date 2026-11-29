-- 20b_ask_views.sql
-- The ONLY objects the AI may read. Plain column names so a small model can use them.
CREATE OR REPLACE VIEW v_ask_alerts AS
SELECT a.alert_id, sp.scientific_name AS species, p.category_code AS iucn_category,
       a.alert_status AS status, s.event_date AS sighting_date,
       NVL(ar.province, 'UNKNOWN AREA') AS province
  FROM alerts a
  JOIN protected_species p ON p.protected_id = a.protected_id
  JOIN species sp ON sp.species_id = p.species_id
  JOIN sightings s ON s.sighting_id = a.sighting_id
  LEFT JOIN areas ar ON ar.area_id = a.area_id;

CREATE OR REPLACE VIEW v_ask_monthly_sightings AS
SELECT month_start, sightings FROM v_q4_monthly_sightings;

CREATE OR REPLACE VIEW v_ask_rejections AS
SELECT rule_code AS reason, rule_description AS description, rejected_rows FROM v_q3_rejections;

CREATE OR REPLACE VIEW v_ask_top_protected AS
SELECT scientific_name AS species, category_code AS iucn_category, sightings
  FROM v_q1_top_protected_species;

GRANT SELECT ON v_ask_alerts           TO ask_reader;
GRANT SELECT ON v_ask_monthly_sightings TO ask_reader;
GRANT SELECT ON v_ask_rejections       TO ask_reader;
GRANT SELECT ON v_ask_top_protected    TO ask_reader;

SELECT name, type, line, text FROM user_errors;   -- must be no rows