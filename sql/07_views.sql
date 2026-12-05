-- =====================================================================
-- Food Safe Watch - 07_views.sql
-- Run as FOODSAFE (XEPDB1), AFTER 06_pkg_app.sql.
--
-- ANSWERS AND FACTS: one view per question from the proposal.
-- The charts (notebook) and the website read these views, so every
-- answer comes from ONE place in the database.
--
--   v_q1_grade_c_by_borough   Q1 Which boroughs have the most grade C restaurants?
--   v_q2_top_violations       Q2 Which violations are the most common?
--   v_q3_cuisine_scores       Q3 Which cuisine types have the highest average score?
--   v_q4_open_alerts          Q4 How many alerts ... are still open?
--   v_q4_open_reinspections   Q4 ... and re-inspections are still open?
--   v_monthly_scores          Q5 history used by the prediction (step 8)
--   v_violation_categories    finding: which kind of problem is most common
--
-- The test restaurant used in the demo (ID 99999901) is left out of the
-- answers, so they describe the real city data only.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Q1 - Grade C inspections per borough.
-- Shows the COUNT and the PERCENTAGE: a big borough has more of
-- everything, so the percentage is the fair comparison.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q1_grade_c_by_borough AS
SELECT b.borough_name,
       COUNT(*)                                            AS inspections,
       SUM(CASE WHEN i.grade = 'C' THEN 1 ELSE 0 END)      AS grade_c,
       ROUND(100 * SUM(CASE WHEN i.grade = 'C' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_grade_c,
       ROUND(AVG(i.score), 1)                              AS avg_score
FROM   inspections i
JOIN   restaurants r ON r.restaurant_id = i.restaurant_id
JOIN   boroughs b    ON b.borough_id    = r.borough_id
WHERE  r.restaurant_id <> 99999901
GROUP  BY b.borough_name;

-- ---------------------------------------------------------------------
-- Q2 - How often each violation was cited, most common first.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q2_top_violations AS
SELECT v.violation_code,
       SUBSTR(v.description, 1, 80)  AS short_description,
       v.category,
       v.critical_flag,
       COUNT(*)                      AS times_cited,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS rank_no
FROM   inspection_violations iv
JOIN   violation_codes v ON v.violation_code = iv.violation_code
JOIN   inspections i     ON i.inspection_id  = iv.inspection_id
WHERE  i.restaurant_id <> 99999901
GROUP  BY v.violation_code, SUBSTR(v.description, 1, 80), v.category, v.critical_flag;

-- ---------------------------------------------------------------------
-- Q3 - Average score per cuisine (higher score = worse).
-- Only cuisines with at least 50 inspections: an average of 3 inspections
-- would not be a fair comparison.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q3_cuisine_scores AS
SELECT c.cuisine_name,
       COUNT(*)                                            AS inspections,
       ROUND(AVG(i.score), 1)                              AS avg_score,
       ROUND(100 * SUM(CASE WHEN i.grade = 'C' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_grade_c
FROM   inspections i
JOIN   restaurants r ON r.restaurant_id = i.restaurant_id
JOIN   cuisines c    ON c.cuisine_id    = r.cuisine_id
WHERE  r.restaurant_id <> 99999901
GROUP  BY c.cuisine_name
HAVING COUNT(*) >= 50;

-- ---------------------------------------------------------------------
-- Q4 - Alerts that are not closed yet, per type and status.
-- (This one includes everything, test restaurant too: it is the live
--  "work to do" list.)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q4_open_alerts AS
SELECT alert_type,
       status,
       COUNT(*) AS alerts
FROM   alerts
WHERE  status <> 'CLOSED'
GROUP  BY alert_type, status;

-- Q4 - Re-inspections still to do, and how many are already overdue.
CREATE OR REPLACE VIEW v_q4_open_reinspections AS
SELECT status,
       COUNT(*)                                             AS reinspections,
       SUM(CASE WHEN due_date < TRUNC(SYSDATE) THEN 1 ELSE 0 END) AS overdue
FROM   reinspections
GROUP  BY status;

-- ---------------------------------------------------------------------
-- Q5 history - inspections and average score per borough per month.
-- Step 8 uses it to predict next month's average score.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_monthly_scores AS
SELECT b.borough_name,
       TRUNC(i.inspection_date, 'MM')  AS month_start,
       COUNT(*)                        AS inspections,
       ROUND(AVG(i.score), 2)          AS avg_score
FROM   inspections i
JOIN   restaurants r ON r.restaurant_id = i.restaurant_id
JOIN   boroughs b    ON b.borough_id    = r.borough_id
WHERE  r.restaurant_id <> 99999901
GROUP  BY b.borough_name, TRUNC(i.inspection_date, 'MM');

-- ---------------------------------------------------------------------
-- Finding - which KIND of problem is most common (from the free-text
-- categories made in step 3), with its share of all violations.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_violation_categories AS
SELECT v.category,
       COUNT(*)                                          AS times_cited,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct_of_all
FROM   inspection_violations iv
JOIN   violation_codes v ON v.violation_code = iv.violation_code
JOIN   inspections i     ON i.inspection_id  = iv.inspection_id
WHERE  i.restaurant_id <> 99999901
GROUP  BY v.category;

-- =====================================================================
-- THE ANSWERS - run each with Ctrl+Enter
-- =====================================================================

-- Q1. Expected: Bronx 9830 inspections, 1188 grade C (12.1%);
--               Staten Island 3226 inspections, 361 grade C (11.2%)
SELECT * FROM v_q1_grade_c_by_borough ORDER BY grade_c DESC;

-- Q2. Expected top 5: 10F 5497, 08A 4815, 04L 3151, 02B 2452, 06D 2426
SELECT rank_no, violation_code, times_cited, critical_flag, category, short_description
FROM   v_q2_top_violations
WHERE  rank_no <= 10
ORDER  BY rank_no;

-- Q3. Expected top: African 20.8, Mexican 17.9, Spanish 17.9,
--                   Latin American 17.8, Caribbean 17.2
SELECT * FROM v_q3_cuisine_scores ORDER BY avg_score DESC FETCH FIRST 10 ROWS ONLY;

-- Q4. Open alerts and open re-inspections
SELECT * FROM v_q4_open_alerts ORDER BY alerts DESC;
SELECT * FROM v_q4_open_reinspections;

-- Finding: kinds of problems. Expected: Pests and animals about 32% (largest)
SELECT * FROM v_violation_categories ORDER BY times_cited DESC;

-- Q5 history: inspections per month (the 2020 drop is COVID)
SELECT month_start, SUM(inspections) AS inspections,
       ROUND(SUM(avg_score * inspections) / SUM(inspections), 2) AS avg_score
FROM   v_monthly_scores
GROUP  BY month_start
ORDER  BY month_start;
