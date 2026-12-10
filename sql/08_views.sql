-- =====================================================================
-- 08_views.sql  Land Parcel Tracker - views
--   v_ai_*  : the only objects the read-only AI user (land_ai) may read
--   v_q1-5  : one view per analysis question, used by the notebook charts
-- Run as land_db. Safe to run again (CREATE OR REPLACE).
-- =====================================================================

-- One row per parcel with its place, land use, acquisition and disputes
CREATE OR REPLACE VIEW v_ai_parcel_summary AS
SELECT p.parcel_id,
       p.parcel_no,
       p.household_id,
       h.household_serial,
       l.province_code,
       l.district_code,
       l.sector_code,
       l.province_code || '-' || l.district_code                       AS district_key,
       l.province_code || '-' || l.district_code || '-' || l.sector_code AS sector_key,
       lu.land_use_name,
       NVL(aq.acquisition_type_name, 'Unknown')                         AS acquisition_type_name,
       ROUND(p.area_sqm, 1)                                             AS area_sqm,
       p.is_registered,
       p.status,
       (SELECT COUNT(*) FROM dispute d
         WHERE d.parcel_id = p.parcel_id)                               AS disputes_total,
       (SELECT COUNT(*) FROM dispute d
         WHERE d.parcel_id = p.parcel_id AND d.status = 'OPEN')         AS disputes_open
FROM parcel p
JOIN household h             ON h.household_id         = p.household_id
JOIN location  l             ON l.location_id          = h.location_id
LEFT JOIN land_use lu        ON lu.land_use_id         = p.land_use_id
LEFT JOIN acquisition_type aq ON aq.acquisition_type_id = p.acquisition_type_id;

-- One row per dispute (no free-text notes, no user ids)
CREATE OR REPLACE VIEW v_ai_dispute_detail AS
SELECT d.dispute_id,
       d.parcel_id,
       ps.sector_key,
       ps.district_key,
       NVL(dt.dispute_type_name, 'Unknown') AS dispute_type_name,
       d.source,
       d.status,
       d.opened_date,
       d.resolution_date
FROM dispute d
JOIN v_ai_parcel_summary ps ON ps.parcel_id      = d.parcel_id
LEFT JOIN dispute_type dt   ON dt.dispute_type_id = d.dispute_type_id;

-- Totals per sector
CREATE OR REPLACE VIEW v_ai_sector_stats AS
SELECT sector_key,
       district_key,
       COUNT(*)                                                    AS parcels,
       SUM(CASE WHEN is_registered = 'Y' THEN 1 ELSE 0 END)        AS registered_parcels,
       SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END)         AS disputed_parcels,
       SUM(disputes_open)                                          AS open_disputes,
       ROUND(100 * SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS dispute_rate_pct,
       ROUND(SUM(area_sqm) / 10000, 1)                             AS area_ha
FROM v_ai_parcel_summary
GROUP BY sector_key, district_key;

-- Totals per district
CREATE OR REPLACE VIEW v_ai_district_stats AS
SELECT district_key,
       COUNT(*)                                                    AS parcels,
       SUM(CASE WHEN is_registered = 'Y' THEN 1 ELSE 0 END)        AS registered_parcels,
       ROUND(100 * SUM(CASE WHEN is_registered = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 2) AS registered_pct,
       SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END)         AS disputed_parcels,
       SUM(disputes_open)                                          AS open_disputes,
       ROUND(100 * SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS dispute_rate_pct
FROM v_ai_parcel_summary
GROUP BY district_key;

-- Totals per land use
CREATE OR REPLACE VIEW v_ai_land_use_stats AS
SELECT NVL(land_use_name, 'Unknown')                               AS land_use_name,
       COUNT(*)                                                    AS parcels,
       SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END)         AS disputed_parcels,
       ROUND(100 * SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS dispute_rate_pct,
       ROUND(AVG(area_sqm))                                        AS avg_area_sqm
FROM v_ai_parcel_summary
GROUP BY NVL(land_use_name, 'Unknown');

-- Totals per acquisition type
CREATE OR REPLACE VIEW v_ai_acquisition_stats AS
SELECT acquisition_type_name,
       COUNT(*)                                                    AS parcels,
       SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END)         AS disputed_parcels,
       ROUND(100 * SUM(CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS dispute_rate_pct,
       ROUND(AVG(area_sqm))                                        AS avg_area_sqm
FROM v_ai_parcel_summary
GROUP BY acquisition_type_name;

-- Prediction per sector (filled by pkg_predict.score_parcels, file 09)
CREATE OR REPLACE VIEW v_ai_sector_risk AS
SELECT ps.sector_key,
       ps.district_key,
       COUNT(DISTINCT ps.parcel_id)                                        AS parcels,
       ROUND(100 * MAX(CASE WHEN r.method = 'SECTOR_RATE'   THEN r.risk_score END), 2) AS sector_rate_pct,
       ROUND(100 * MAX(CASE WHEN r.method = 'DISTRICT_RATE' THEN r.risk_score END), 2) AS district_rate_pct,
       MAX(r.scored_at)                                                    AS scored_at
FROM v_ai_parcel_summary ps
JOIN parcel_risk r ON r.parcel_id = ps.parcel_id
GROUP BY ps.sector_key, ps.district_key;

-- ---------------------------------------------------------------------
-- The five analysis questions (one view each, read by the notebook)
-- ---------------------------------------------------------------------

-- Q1. Which sectors have the most open disputes, and what share of their parcels is disputed?
CREATE OR REPLACE VIEW v_q1_sector_disputes AS
SELECT sector_key, parcels, disputed_parcels, open_disputes, dispute_rate_pct
FROM v_ai_sector_stats;

-- Q2. Which land use has the highest dispute rate?
CREATE OR REPLACE VIEW v_q2_land_use_disputes AS
SELECT land_use_name, parcels, disputed_parcels, dispute_rate_pct, avg_area_sqm
FROM v_ai_land_use_stats;

-- Q3. Does the way the land was acquired change the dispute rate?
CREATE OR REPLACE VIEW v_q3_acquisition_disputes AS
SELECT acquisition_type_name, parcels, disputed_parcels, dispute_rate_pct
FROM v_ai_acquisition_stats;

-- Q4. What share of parcels is registered in each district, next to its dispute rate?
CREATE OR REPLACE VIEW v_q4_district_registration AS
SELECT district_key, parcels, registered_pct, dispute_rate_pct
FROM v_ai_district_stats;

-- Q5. Are larger parcels more often in dispute?
CREATE OR REPLACE VIEW v_q5_area_band_disputes AS
SELECT band_order,
       area_band,
       COUNT(*)                                AS parcels,
       SUM(disputed)                           AS disputed_parcels,
       ROUND(100 * SUM(disputed) / COUNT(*), 2) AS dispute_rate_pct
FROM (SELECT CASE WHEN area_sqm <   500 THEN 1
                  WHEN area_sqm <  2000 THEN 2
                  WHEN area_sqm <  5000 THEN 3
                  WHEN area_sqm < 10000 THEN 4
                  ELSE 5 END AS band_order,
             CASE WHEN area_sqm <   500 THEN 'Under 500 m2'
                  WHEN area_sqm <  2000 THEN '500 - 1,999 m2'
                  WHEN area_sqm <  5000 THEN '2,000 - 4,999 m2'
                  WHEN area_sqm < 10000 THEN '5,000 - 9,999 m2'
                  ELSE '1 ha and above' END AS area_band,
             CASE WHEN disputes_total > 0 THEN 1 ELSE 0 END AS disputed
      FROM v_ai_parcel_summary)
GROUP BY band_order, area_band;

-- ---------------------------------------------------------------------
-- Checks
-- ---------------------------------------------------------------------
SELECT view_name FROM user_views ORDER BY view_name;
-- expected: 12 views (7 V_AI_* and 5 V_Q*)

SELECT COUNT(*) AS parcels FROM v_ai_parcel_summary;
-- expected: same as SELECT COUNT(*) FROM parcel (8,482 after the tests)

SELECT * FROM v_q1_sector_disputes ORDER BY open_disputes DESC FETCH FIRST 5 ROWS ONLY;

SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- expected: no rows selected
