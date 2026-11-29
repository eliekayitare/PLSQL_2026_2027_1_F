-- =====================================================================
-- 10_predictions.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (after 09_views.sql)
--
-- Predicts the number of women who will die of breast and cervical
-- cancer, per country, up to 2030, with TWO methods:
--
--   LINEAR      straight line fitted through the last 10 years
--               (least squares: REGR_SLOPE / REGR_INTERCEPT)
--   MOVING_AVG  last known value + the average yearly change over the
--               last 5 years, repeated for each year ahead
--
-- How the two methods are compared (backtest):
--   pretend the latest data is 5 years old (2018), predict the latest
--   year (2023) with each method, and measure the error against what
--   really happened. The method with the smaller average error is used.
--
-- How the prediction is used in the system:
--   V_PREDICTION_WARNINGS lists countries where deaths are expected to
--   rise by 25% or more by 2030 (shown on the dashboard).
--
-- Also: V_PREDICTION_VS_GLOBOCAN compares our expected change with
-- GLOBOCAN's official projection, and V_SPENDING_FORECAST predicts next
-- year's health spending per person (proposal question 5).
-- Re-running is safe: MERGE updates existing predictions.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Backtest: how accurate is each method? (per country and cancer)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_prediction_backtest AS
WITH latest AS (SELECT MAX(year) AS y FROM v_cancer_yearly),
cut AS (SELECT y - 5 AS c, y FROM latest),
lin AS (   -- line fitted on the 10 years up to the cut-off
  SELECT h.country_code, h.cancer_code,
         REGR_INTERCEPT(h.deaths, h.year) + REGR_SLOPE(h.deaths, h.year) * MAX(cut.y) AS pred
  FROM   v_cancer_yearly h CROSS JOIN cut
  WHERE  h.year BETWEEN cut.c - 9 AND cut.c
  GROUP  BY h.country_code, h.cancer_code
),
mav AS (   -- value at cut-off + 5 x average yearly change of the 5 years before
  SELECT h.country_code, h.cancer_code,
         -- value at cut-off + (average yearly change) x 5 years ahead
         MAX(CASE WHEN h.year = cut.c THEN h.deaths END)
         + (MAX(CASE WHEN h.year = cut.c THEN h.deaths END)
            - MAX(CASE WHEN h.year = cut.c - 5 THEN h.deaths END)) / 5
           * (MAX(cut.y) - MAX(cut.c)) AS pred
  FROM   v_cancer_yearly h CROSS JOIN cut
  GROUP  BY h.country_code, h.cancer_code
),
actual AS (
  SELECT country_code, country_name, cancer, cancer_code, year, deaths
  FROM   v_cancer_yearly WHERE year = (SELECT y FROM latest)
)
SELECT a.country_code, a.country_name, a.cancer, a.cancer_code,
       a.year                                                  AS tested_year,
       ROUND(a.deaths)                                         AS actual_deaths,
       ROUND(GREATEST(l.pred, 0))                              AS linear_pred,
       ROUND(GREATEST(m.pred, 0))                              AS moving_avg_pred,
       ROUND(ABS(GREATEST(l.pred, 0) - a.deaths) / NULLIF(a.deaths, 0) * 100, 2) AS linear_error_pct,
       ROUND(ABS(GREATEST(m.pred, 0) - a.deaths) / NULLIF(a.deaths, 0) * 100, 2) AS moving_avg_error_pct
FROM   actual a
JOIN   lin l ON l.country_code = a.country_code AND l.cancer_code = a.cancer_code
JOIN   mav m ON m.country_code = a.country_code AND m.cancer_code = a.cancer_code;

COMMENT ON TABLE v_prediction_backtest IS
  'Test of the two prediction methods: using data only up to 5 years before the latest year, each method predicts the latest year; the error % compares the prediction with the real number of deaths.';

-- Average error of each method (the smaller one wins)
CREATE OR REPLACE VIEW v_prediction_accuracy AS
SELECT 'LINEAR' AS method, cancer,
       ROUND(AVG(linear_error_pct), 2)     AS avg_error_pct,
       ROUND(MEDIAN(linear_error_pct), 2)  AS median_error_pct
FROM   v_prediction_backtest GROUP BY cancer
UNION ALL
SELECT 'MOVING_AVG', cancer,
       ROUND(AVG(moving_avg_error_pct), 2),
       ROUND(MEDIAN(moving_avg_error_pct), 2)
FROM   v_prediction_backtest GROUP BY cancer;

COMMENT ON TABLE v_prediction_accuracy IS
  'Average and median error (%) of each prediction method in the backtest, per cancer. The method with the lower error is the better one.';

-- ---------------------------------------------------------------------
-- 2. Package: compute and store the predictions
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE cm_predict_pkg AS

  c_fit_years    CONSTANT PLS_INTEGER := 10;   -- years used by LINEAR
  c_change_years CONSTANT PLS_INTEGER := 5;    -- years used by MOVING_AVG

  e_bad_target_year EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bad_target_year, -20401);

  -- Analyst only. Predicts deaths for every country and cancer, for each
  -- year after the latest data up to p_to_year, with both methods.
  PROCEDURE run_predictions (p_username IN VARCHAR2, p_to_year IN NUMBER DEFAULT 2030);

  -- The method with the lower average backtest error
  FUNCTION best_method RETURN VARCHAR2;

END cm_predict_pkg;
/

CREATE OR REPLACE PACKAGE BODY cm_predict_pkg AS

  FUNCTION best_method RETURN VARCHAR2 IS
    v_method VARCHAR2(12);
  BEGIN
    SELECT method INTO v_method
    FROM  (SELECT method, AVG(avg_error_pct) AS err
           FROM   v_prediction_accuracy GROUP BY method ORDER BY err)
    WHERE  ROWNUM = 1;
    RETURN v_method;
  END best_method;

  PROCEDURE run_predictions (p_username IN VARCHAR2, p_to_year IN NUMBER DEFAULT 2030) IS
    v_user   app_users%ROWTYPE;
    v_latest NUMBER;

    CURSOR c_pred (p_latest NUMBER, p_to NUMBER) IS
      WITH hist AS (
        SELECT country_code, cancer_code, year, deaths FROM v_cancer_yearly
      ),
      lin AS (
        SELECT country_code, cancer_code,
               REGR_SLOPE(deaths, year)     AS slope,
               REGR_INTERCEPT(deaths, year) AS icpt
        FROM   hist
        WHERE  year > p_latest - c_fit_years
        GROUP  BY country_code, cancer_code
      ),
      mav AS (
        SELECT country_code, cancer_code,
               MAX(CASE WHEN year = p_latest THEN deaths END) AS last_val,
               (MAX(CASE WHEN year = p_latest THEN deaths END)
                - MAX(CASE WHEN year = p_latest - c_change_years THEN deaths END)) / c_change_years AS avg_change
        FROM   hist
        GROUP  BY country_code, cancer_code
      ),
      yrs AS (
        SELECT p_latest + LEVEL AS yr FROM dual CONNECT BY LEVEL <= p_to - p_latest
      )
      SELECT l.country_code, l.cancer_code, y.yr AS target_year,
             CAST('LINEAR' AS VARCHAR2(12)) AS method,
             GREATEST(ROUND(l.icpt + l.slope * y.yr, 2), 0) AS predicted_value
      FROM   lin l CROSS JOIN yrs y
      UNION ALL
      SELECT m.country_code, m.cancer_code, y.yr, CAST('MOVING_AVG' AS VARCHAR2(12)),
             GREATEST(ROUND(m.last_val + m.avg_change * (y.yr - p_latest), 2), 0)
      FROM   mav m CROSS JOIN yrs y;

    TYPE t_preds IS TABLE OF c_pred%ROWTYPE;
    v_preds t_preds;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);

    SELECT MAX(year) INTO v_latest FROM v_cancer_yearly;
    IF p_to_year IS NULL OR p_to_year <= v_latest OR p_to_year > 2050 THEN
      RAISE_APPLICATION_ERROR(-20401,
        'The target year must be after ' || v_latest || ' (the latest data) and no later than 2050.');
    END IF;

    OPEN c_pred(v_latest, p_to_year);
    FETCH c_pred BULK COLLECT INTO v_preds;
    CLOSE c_pred;

    FORALL i IN 1 .. v_preds.COUNT
      MERGE INTO predictions t
      USING (SELECT v_preds(i).country_code    AS country_code,
                    v_preds(i).cancer_code     AS cancer_code,
                    v_preds(i).target_year     AS target_year,
                    v_preds(i).method          AS method,
                    v_preds(i).predicted_value AS predicted_value
             FROM dual) s
      ON (t.country_code = s.country_code AND t.cancer_code = s.cancer_code
          AND t.measure = 'MORTALITY' AND t.target_year = s.target_year AND t.method = s.method)
      WHEN MATCHED THEN UPDATE SET
        t.predicted_value = s.predicted_value, t.created_by = v_user.user_id, t.created_at = SYSTIMESTAMP
      WHEN NOT MATCHED THEN INSERT
        (country_code, cancer_code, measure, target_year, method, predicted_value, created_by)
      VALUES
        (s.country_code, s.cancer_code, 'MORTALITY', s.target_year, s.method, s.predicted_value, v_user.user_id);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE(v_preds.COUNT || ' predictions saved (' || (v_latest + 1) || '-' || p_to_year
                         || ', both methods) by ' || v_user.username
                         || '. Best method in the backtest: ' || best_method || '.');
  END run_predictions;

END cm_predict_pkg;
/

-- ---------------------------------------------------------------------
-- 3. Readable predictions (both methods side by side)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_predictions AS
SELECT p.country_code, c.country_name, t.cancer_name AS cancer, p.cancer_code,
       p.target_year AS year,
       MAX(CASE WHEN p.method = 'LINEAR'     THEN ROUND(p.predicted_value) END) AS linear_pred_deaths,
       MAX(CASE WHEN p.method = 'MOVING_AVG' THEN ROUND(p.predicted_value) END) AS moving_avg_pred_deaths
FROM   predictions p
JOIN   countries    c ON c.country_code = p.country_code
JOIN   cancer_types t ON t.cancer_code  = p.cancer_code
WHERE  p.measure = 'MORTALITY'
GROUP  BY p.country_code, c.country_name, t.cancer_name, p.cancer_code, p.target_year;

COMMENT ON TABLE v_predictions IS
  'Predicted number of women dying of each cancer per country and future year, with the LINEAR and MOVING_AVG methods side by side.';

-- ---------------------------------------------------------------------
-- 4. Warnings: deaths expected to rise by 25% or more by the last
--    predicted year (best method)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_prediction_warnings AS
WITH best AS (
  SELECT method FROM (SELECT method, AVG(avg_error_pct) err
                      FROM v_prediction_accuracy GROUP BY method ORDER BY err)
  WHERE ROWNUM = 1
),
last_year AS (SELECT MAX(target_year) AS y FROM predictions),
now_ AS (
  SELECT country_code, cancer_code, year, deaths
  FROM   v_cancer_yearly WHERE year = (SELECT MAX(year) FROM v_cancer_yearly)
)
SELECT n.country_code, c.country_name, t.cancer_name AS cancer, n.cancer_code,
       n.year                         AS latest_year,
       ROUND(n.deaths)                AS latest_deaths,
       p.target_year                  AS forecast_year,
       ROUND(p.predicted_value)       AS forecast_deaths,
       ROUND((p.predicted_value - n.deaths) / NULLIF(n.deaths, 0) * 100, 1) AS expected_rise_pct,
       p.method,
       'Deaths from ' || LOWER(t.cancer_name) || ' in ' || c.country_name || ' are expected to rise by '
       || ROUND((p.predicted_value - n.deaths) / NULLIF(n.deaths, 0) * 100) || '% by ' || p.target_year
       || ' (' || ROUND(n.deaths) || ' -> ' || ROUND(p.predicted_value) || ').' AS warning
FROM   now_ n
JOIN   predictions  p ON p.country_code = n.country_code AND p.cancer_code = n.cancer_code
                     AND p.measure = 'MORTALITY'
                     AND p.target_year = (SELECT y FROM last_year)
                     AND p.method = (SELECT method FROM best)
JOIN   countries    c ON c.country_code = n.country_code
JOIN   cancer_types t ON t.cancer_code  = n.cancer_code
WHERE  (p.predicted_value - n.deaths) / NULLIF(n.deaths, 0) * 100 >= 25;

COMMENT ON TABLE v_prediction_warnings IS
  'Countries where the number of women dying of a cancer is predicted (best method) to rise by 25% or more between the latest year and the last forecast year.';

-- ---------------------------------------------------------------------
-- 5. Our forecast vs GLOBOCAN's official projection
--    (compared as % change, because GBD and GLOBOCAN estimate different
--     starting levels)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_prediction_vs_globocan AS
WITH best AS (
  SELECT method FROM (SELECT method, AVG(avg_error_pct) err
                      FROM v_prediction_accuracy GROUP BY method ORDER BY err)
  WHERE ROWNUM = 1
),
ours AS (
  SELECT country_code, cancer_code,
         MAX(CASE WHEN target_year = 2024 THEN predicted_value END) AS p2024,
         MAX(CASE WHEN target_year = 2030 THEN predicted_value END) AS p2030
  FROM   predictions
  WHERE  measure = 'MORTALITY' AND method = (SELECT method FROM best)
  GROUP  BY country_code, cancer_code
),
glo AS (
  SELECT p.country_code, p.cancer_code,
         MAX(p.base_value) AS g2024,
         MAX(CASE WHEN p.proj_year = 2030 THEN p.predicted_value END) AS g2030
  FROM   cancer_projections p
  JOIN   load_batches b ON b.batch_id = p.batch_id AND b.status = 'APPROVED'
  WHERE  p.measure = 'MORTALITY'
  GROUP  BY p.country_code, p.cancer_code
)
SELECT o.country_code, c.country_name, t.cancer_name AS cancer, o.cancer_code,
       ROUND((o.p2030 - o.p2024) / NULLIF(o.p2024, 0) * 100, 1) AS our_change_2024_2030_pct,
       ROUND((g.g2030 - g.g2024) / NULLIF(g.g2024, 0) * 100, 1) AS globocan_change_2024_2030_pct,
       ROUND(o.p2030) AS our_deaths_2030,
       g.g2030        AS globocan_deaths_2030
FROM   ours o
JOIN   glo g          ON g.country_code = o.country_code AND g.cancer_code = o.cancer_code
JOIN   countries c    ON c.country_code = o.country_code
JOIN   cancer_types t ON t.cancer_code  = o.cancer_code;

COMMENT ON TABLE v_prediction_vs_globocan IS
  'Expected % change in deaths 2024-2030: our forecast (best method, from GBD history) vs GLOBOCAN''s official projection.';

-- ---------------------------------------------------------------------
-- 6. Q5: next year's health spending per person
--    Uses MOVING_AVG (last value + average yearly change over the last
--    5 years), the method that won the backtest. A straight line through
--    10 years is shown too: it fails for countries whose spending dropped
--    sharply and then levelled off (e.g. Sudan, Sierra Leone), where it
--    keeps falling towards $0.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_spending_forecast AS
WITH s AS (
  SELECT h.country_code, h.value_year, h.indicator_value
  FROM   health_indicator_values h
  JOIN   load_batches b ON b.batch_id = h.batch_id AND b.status = 'APPROVED'
  WHERE  h.indicator_code = 'SH.XPD.CHEX.PC.CD'
),
lastyr AS (SELECT country_code, MAX(value_year) AS y FROM s GROUP BY country_code),
fit AS (
  SELECT s.country_code, l.y AS last_year,
         REGR_SLOPE(s.indicator_value, s.value_year)     AS slope,
         REGR_INTERCEPT(s.indicator_value, s.value_year) AS icpt,
         MAX(CASE WHEN s.value_year = l.y     THEN s.indicator_value END) AS last_value,
         MAX(CASE WHEN s.value_year = l.y - 5 THEN s.indicator_value END) AS value_5y_before
  FROM   s JOIN lastyr l ON l.country_code = s.country_code
  WHERE  s.value_year > l.y - 10
  GROUP  BY s.country_code, l.y
)
SELECT f.country_code, c.country_name,
       f.last_year,
       ROUND(f.last_value, 2)                                                   AS last_spending_usd,
       f.last_year + 1                                                          AS forecast_year,
       ROUND(GREATEST(f.last_value + (f.last_value - f.value_5y_before) / 5, 0), 2) AS forecast_spending_usd,
       ROUND((f.last_value - f.value_5y_before) / 5, 2)                         AS avg_yearly_change_usd,
       ROUND(GREATEST(f.icpt + f.slope * (f.last_year + 1), 0), 2)              AS linear_forecast_usd
FROM   fit f JOIN countries c ON c.country_code = f.country_code;

COMMENT ON TABLE v_spending_forecast IS
  'Health spending per person (US$): last known value and next year''s forecast (MOVING_AVG: last value + average yearly change over the last 5 years). linear_forecast_usd shows the straight-line method for comparison.';

-- =====================================================================
-- Run and show the results
-- =====================================================================
SET SERVEROUTPUT ON
SET PAGESIZE 100
SET LINESIZE 200

EXEC cm_predict_pkg.run_predictions('analyst', 2030);

PROMPT
PROMPT === Which method is more accurate? (backtest: predict 2023 from data up to 2018) ===
SELECT * FROM v_prediction_accuracy ORDER BY cancer, avg_error_pct;

PROMPT
PROMPT === Warnings: deaths expected to rise 25% or more (top 10) ===
SELECT country_name, cancer, latest_deaths, forecast_year, forecast_deaths, expected_rise_pct
FROM   v_prediction_warnings
ORDER  BY expected_rise_pct DESC
FETCH  FIRST 10 ROWS ONLY;
SELECT COUNT(*) AS warnings FROM v_prediction_warnings;

PROMPT
PROMPT === Our forecast vs GLOBOCAN (average % change 2024-2030) ===
SELECT cancer,
       ROUND(AVG(our_change_2024_2030_pct), 1)      AS our_avg_change_pct,
       ROUND(AVG(globocan_change_2024_2030_pct), 1) AS globocan_avg_change_pct
FROM   v_prediction_vs_globocan GROUP BY cancer ORDER BY cancer;

PROMPT
PROMPT === Rwanda ===
SELECT cancer, year, linear_pred_deaths, moving_avg_pred_deaths
FROM   v_predictions WHERE country_code = 'RWA' AND year IN (2025, 2030)
ORDER  BY cancer, year;

PROMPT
PROMPT === Q5: health spending per person next year (lowest 5 forecasts) ===
SELECT country_name, last_year, last_spending_usd, forecast_year, forecast_spending_usd, linear_forecast_usd
FROM   v_spending_forecast ORDER BY forecast_spending_usd FETCH FIRST 5 ROWS ONLY;
