-- =====================================================================
-- Food Safe Watch - 09_ai_views.sql
-- Run as FOODSAFE (XEPDB1), AFTER 09a_ai_user_as_system.sql and 08_prediction.sql.
--
-- "ASK YOUR SYSTEM": the views the AI is allowed to read.
--   * Plain column names, so the AI understands them.
--   * Summaries and facts only - no user accounts, no history table.
--   * The test restaurant from the demos (ID 99999901) is left out.
--   * AI_READER may SELECT these views and NOTHING else.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Per borough: inspections, grades, average score
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_borough_summary AS
SELECT b.borough_name                                         AS borough,
       COUNT(DISTINCT r.restaurant_id)                        AS restaurants,
       COUNT(*)                                               AS inspections,
       SUM(CASE WHEN i.grade = 'A' THEN 1 ELSE 0 END)         AS grade_a_inspections,
       SUM(CASE WHEN i.grade = 'B' THEN 1 ELSE 0 END)         AS grade_b_inspections,
       SUM(CASE WHEN i.grade = 'C' THEN 1 ELSE 0 END)         AS grade_c_inspections,
       ROUND(100 * SUM(CASE WHEN i.grade = 'C' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_grade_c,
       ROUND(AVG(i.score), 1)                                 AS average_score,
       MIN(i.inspection_date)                                 AS first_inspection,
       MAX(i.inspection_date)                                 AS last_inspection
FROM   inspections i
JOIN   restaurants r ON r.restaurant_id = i.restaurant_id
JOIN   boroughs b    ON b.borough_id    = r.borough_id
WHERE  r.restaurant_id <> 99999901
GROUP  BY b.borough_name;

-- ---------------------------------------------------------------------
-- 2. The 25 most common violations
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_top_violations AS
SELECT rank_no            AS rank,
       violation_code,
       short_description  AS description,
       category,
       critical_flag,
       times_cited
FROM   v_q2_top_violations
WHERE  rank_no <= 25;

-- ---------------------------------------------------------------------
-- 3. Cuisines (at least 50 inspections) and their average score
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_cuisine_scores AS
SELECT cuisine_name AS cuisine, inspections, avg_score AS average_score, pct_grade_c
FROM   v_q3_cuisine_scores;

-- ---------------------------------------------------------------------
-- 4. Kinds of problems (categories made from the free text)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_violation_categories AS
SELECT category, times_cited, pct_of_all AS percent_of_all_violations
FROM   v_violation_categories;

-- ---------------------------------------------------------------------
-- 5. Open work: alerts and re-inspections not finished yet
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_open_work AS
SELECT 'Open alerts: ' || alert_type AS item, SUM(alerts) AS how_many
FROM   v_q4_open_alerts
GROUP  BY alert_type
UNION ALL
SELECT 'Re-inspections ' || status, reinspections FROM v_q4_open_reinspections
UNION ALL
SELECT 'Re-inspections overdue', SUM(overdue) FROM v_q4_open_reinspections WHERE status = 'SCHEDULED';

-- ---------------------------------------------------------------------
-- 6. Inspections and average score per year
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_yearly AS
SELECT EXTRACT(YEAR FROM month_start) AS year,
       SUM(inspections)               AS inspections,
       ROUND(SUM(avg_score * inspections) / SUM(inspections), 1) AS average_score
FROM   v_monthly_scores
GROUP  BY EXTRACT(YEAR FROM month_start);

-- ---------------------------------------------------------------------
-- 7. Next month's predicted average score (step 8)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_prediction AS
SELECT borough_name                     AS borough,
       TO_CHAR(target_month, 'Mon YYYY') AS for_month,
       best_method                      AS method_used,
       best_forecast                    AS predicted_average_score,
       warning                          AS above_warning_limit
FROM   v_q5_prediction;

-- ---------------------------------------------------------------------
-- 8. One row per restaurant with its LATEST inspection
--    (used to answer questions about a named restaurant)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_restaurants AS
SELECT r.dba_name                AS restaurant_name,
       b.borough_name            AS borough,
       c.cuisine_name            AS cuisine,
       TRIM(r.building || ' ' || r.street) AS address,
       r.status,
       li.inspection_date        AS latest_inspection_date,
       li.score                  AS latest_score,
       li.grade                  AS latest_grade,
       (SELECT COUNT(*) FROM inspections x WHERE x.restaurant_id = r.restaurant_id) AS inspections
FROM   restaurants r
JOIN   boroughs b      ON b.borough_id = r.borough_id
LEFT   JOIN cuisines c ON c.cuisine_id = r.cuisine_id
LEFT   JOIN (SELECT restaurant_id, inspection_date, score, grade,
                    ROW_NUMBER() OVER (PARTITION BY restaurant_id
                                       ORDER BY inspection_date DESC, score DESC) AS rn
             FROM   inspections) li
       ON li.restaurant_id = r.restaurant_id AND li.rn = 1
WHERE  r.restaurant_id <> 99999901;

-- =====================================================================
-- 9. AI_READER may READ these views - and nothing else
-- =====================================================================
GRANT SELECT ON v_ai_borough_summary      TO ai_reader;
GRANT SELECT ON v_ai_top_violations       TO ai_reader;
GRANT SELECT ON v_ai_cuisine_scores       TO ai_reader;
GRANT SELECT ON v_ai_violation_categories TO ai_reader;
GRANT SELECT ON v_ai_open_work            TO ai_reader;
GRANT SELECT ON v_ai_yearly               TO ai_reader;
GRANT SELECT ON v_ai_prediction           TO ai_reader;
GRANT SELECT ON v_ai_restaurants          TO ai_reader;

-- Check: AI_READER's permissions = 8 rows, all SELECT, all on V_AI_ views
SELECT table_name, privilege FROM user_tab_privs
WHERE  grantee = 'AI_READER' ORDER BY table_name;

-- Look at what the AI will see (Ctrl+Enter each)
SELECT * FROM v_ai_borough_summary;
SELECT * FROM v_ai_open_work;
SELECT * FROM v_ai_prediction;
SELECT * FROM v_ai_restaurants WHERE restaurant_name LIKE '%PIZZA%' FETCH FIRST 5 ROWS ONLY;

-- =====================================================================
-- 10. PROOF that AI_READER is read-only (demo step 12)
--     Make a new connection in SQL Developer:
--        user ai_reader / password AiReader2026 / service name XEPDB1
--     and run these THREE lines there (not as foodsafe):
-- =====================================================================
--   SELECT * FROM foodsafe.v_ai_borough_summary;            -- WORKS
--   SELECT * FROM foodsafe.inspections;                     -- FAILS: ORA-00942 (cannot see tables)
--   DELETE FROM foodsafe.v_ai_restaurants;                  -- FAILS: ORA-01031 (no right to change)
