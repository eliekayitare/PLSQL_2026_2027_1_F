-- Project: Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Step 10: one view per proposal question; the notebook and the AI read only from these views.

-- Q1: Which makes and models have the most complaints involving a crash,
--     fire, injury or death?
CREATE OR REPLACE VIEW v_q1_model_safety AS
SELECT mk.make_name,
       md.model_name,
       COUNT(*)                                                    AS total_complaints,
       COUNT(CASE WHEN c.crash_flag = 'Y' THEN 1 END)              AS crash_complaints,
       COUNT(CASE WHEN c.fire_flag  = 'Y' THEN 1 END)              AS fire_complaints,
       SUM(c.injured)                                              AS people_injured,
       SUM(c.deaths)                                               AS deaths,
       COUNT(CASE WHEN c.crash_flag = 'Y' OR c.fire_flag = 'Y'
                    OR c.injured > 0 OR c.deaths > 0 THEN 1 END)   AS serious_complaints
FROM   complaints c
JOIN   models md ON md.model_id = c.model_id
JOIN   makes  mk ON mk.make_id  = md.make_id
GROUP  BY mk.make_name, md.model_name;

-- Q2: Which components fail most, and how does this change by model year?
CREATE OR REPLACE VIEW v_q2_component_by_year AS
SELECT NVL(cp.component_group, 'UNKNOWN') AS component_group,
       c.model_year,
       COUNT(*)                           AS complaints
FROM   complaints c
LEFT   JOIN components cp ON cp.component_id = c.component_id
GROUP  BY NVL(cp.component_group, 'UNKNOWN'), c.model_year;

-- Q3: Which models have rapidly rising complaints but no recall yet?
--     Recent = the 12 months before the latest complaint in the data;
--     previous = the 12 months before that. Only models with at least 10
--     recent complaints. "No recall" = the model has no row in RECALLS
--     (a recall filed under a different spelling of the model would be missed).
CREATE OR REPLACE VIEW v_q3_early_warning AS
WITH bounds AS (
  SELECT MAX(received_date) AS mx FROM complaints
),
per_model AS (
  SELECT c.model_id,
         COUNT(CASE WHEN c.received_date >  ADD_MONTHS(b.mx, -12) THEN 1 END) AS recent_12m,
         COUNT(CASE WHEN c.received_date >  ADD_MONTHS(b.mx, -24)
                     AND c.received_date <= ADD_MONTHS(b.mx, -12) THEN 1 END) AS previous_12m
  FROM   complaints c
  CROSS  JOIN bounds b
  GROUP  BY c.model_id
)
SELECT mk.make_name,
       md.model_name,
       p.previous_12m,
       p.recent_12m,
       p.recent_12m - p.previous_12m                                               AS increase,
       ROUND(100 * (p.recent_12m - p.previous_12m) / NULLIF(p.previous_12m, 0), 1) AS pct_increase
FROM   per_model p
JOIN   models md ON md.model_id = p.model_id
JOIN   makes  mk ON mk.make_id  = md.make_id
WHERE  p.recent_12m >= 10
AND    p.recent_12m >  p.previous_12m
AND    NOT EXISTS (SELECT 1 FROM recalls r WHERE r.model_id = p.model_id);

-- Q4: Which recalled models still receive complaints after the recall date?
--     Complaints must be for the same model and model year, received after
--     the recall date, and in the same component group as the recall
--     (the part of the component name before the first ':').
--     Recalls dated before the complaint data starts (2015) are left out,
--     because every complaint in the data would otherwise count as "after" them.
CREATE OR REPLACE VIEW v_q4_complaints_after_recall AS
SELECT mk.make_name,
       md.model_name,
       r.model_year,
       r.campaign_no,
       r.component_name,
       r.recall_date,
       COUNT(c.cmplid) AS complaints_after_recall
FROM   recalls r
JOIN   models md ON md.model_id = r.model_id
JOIN   makes  mk ON mk.make_id  = md.make_id
JOIN   complaints c
         ON  c.model_id      = r.model_id
         AND c.model_year    = r.model_year
         AND c.received_date > r.recall_date
JOIN   components cp
         ON  cp.component_id    = c.component_id
         AND cp.component_group = SUBSTR(r.component_name, 1, INSTR(r.component_name || ':', ':') - 1)
WHERE  r.recall_date >= (SELECT MIN(received_date) FROM complaints)
GROUP  BY mk.make_name, md.model_name, r.model_year, r.campaign_no,
          r.component_name, r.recall_date;

-- Q5: How many days pass between the first complaint and the recall?
--     Only recalls that have at least one earlier complaint (same model,
--     model year and component group). The complaint data starts in 2015,
--     so "first complaint" means the first one in the loaded data, and
--     recalls dated before that are left out.
CREATE OR REPLACE VIEW v_q5_days_to_recall AS
SELECT mk.make_name,
       md.model_name,
       r.model_year,
       r.campaign_no,
       r.component_name,
       r.recall_date,
       MIN(c.received_date)                 AS first_complaint,
       r.recall_date - MIN(c.received_date) AS days_to_recall,
       COUNT(c.cmplid)                      AS complaints_before_recall
FROM   recalls r
JOIN   models md ON md.model_id = r.model_id
JOIN   makes  mk ON mk.make_id  = md.make_id
JOIN   complaints c
         ON  c.model_id      = r.model_id
         AND c.model_year    = r.model_year
         AND c.received_date <= r.recall_date
JOIN   components cp
         ON  cp.component_id    = c.component_id
         AND cp.component_group = SUBSTR(r.component_name, 1, INSTR(r.component_name || ':', ':') - 1)
WHERE  r.recall_date >= (SELECT MIN(received_date) FROM complaints)
GROUP  BY mk.make_name, md.model_name, r.model_year, r.campaign_no,
          r.component_name, r.recall_date;

-- Trend: complaints per month (also the input for the Step 11 forecast)
CREATE OR REPLACE VIEW v_complaints_by_month AS
SELECT mk.make_name,
       TRUNC(c.received_date, 'MM') AS month_start,
       COUNT(*)                     AS complaints
FROM   complaints c
JOIN   models md ON md.model_id = c.model_id
JOIN   makes  mk ON mk.make_id  = md.make_id
GROUP  BY mk.make_name, TRUNC(c.received_date, 'MM');

SELECT view_name FROM user_views WHERE view_name LIKE 'V\_%' ESCAPE '\' ORDER BY view_name;
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
SELECT 'v_q1_model_safety'            AS view_name, COUNT(*) AS rows_returned FROM v_q1_model_safety
UNION ALL SELECT 'v_q2_component_by_year',       COUNT(*) FROM v_q2_component_by_year
UNION ALL SELECT 'v_q3_early_warning',           COUNT(*) FROM v_q3_early_warning
UNION ALL SELECT 'v_q4_complaints_after_recall', COUNT(*) FROM v_q4_complaints_after_recall
UNION ALL SELECT 'v_q5_days_to_recall',          COUNT(*) FROM v_q5_days_to_recall
UNION ALL SELECT 'v_complaints_by_month',        COUNT(*) FROM v_complaints_by_month;
