-- =====================================================================
-- 13_prediction.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- PREDICTION: forecast the next week, compare two methods, use the winner to warn.
--
-- WHAT IS PREDICTED (per site, per week, weeks run Monday to Sunday)
--   RAIN_MM   total rainfall of the week (mm)
--   TEMP_MAX  the hottest day of the week (C), because the heat limits are about single days
-- THE TWO METHODS
--   SEASONAL_AVG  the average of the same week of the year in earlier years
--   MOVING_AVG    the average of the last 4 complete weeks
-- HOW WE DECIDE WHICH IS BETTER (a backtest, no peeking at the future)
--   For every week of 2025 we predict it using ONLY earlier data, then measure the average
--   size of the mistake (mean absolute error, MAE). The lower MAE wins, per variable.
-- HOW IT IS USED IN THE SYSTEM
--   pkg_forecast.run_forecast forecasts the week after the loaded history with BOTH methods,
--   stores every forecast in `predictions`, and raises PREDICTED heat alerts from the winning
--   method. Those alerts go through the same triggers as real alerts (severity, phone tasks, audit).
-- HONEST NOTES FOR THE REPORT
--   * The loaded history ends on 2025-12-28 (last complete week), so the forecast is for the week
--     starting 2025-12-29. With live daily data the same procedure forecasts the coming week.
--   * Weeks with a missing day (rejected or missing rows) are left out of the weekly series.
-- Needs (run first): 05_pkg_load (data loaded), 07_alerts, 10_audit.
-- Error numbers: -20060 no history loaded  -20061 forecast already raised alerts
--                -20062 no backtest result
-- =====================================================================

-- ---------- 1. the weekly series (complete weeks only) ----------
CREATE OR REPLACE VIEW v_weekly_weather AS
SELECT w.site_id,
       TRUNC(w.weather_date, 'IW')                                 AS wk_start,
       TO_NUMBER(TO_CHAR(TRUNC(w.weather_date, 'IW'), 'IW'))       AS iso_week,
       TO_NUMBER(TO_CHAR(TRUNC(w.weather_date, 'IW'), 'IYYY'))     AS iso_year,
       CASE WHEN COUNT(w.rain_mm)  = 7 THEN SUM(w.rain_mm)  END    AS rain_week,
       CASE WHEN COUNT(w.temp_max) = 7 THEN MAX(w.temp_max) END    AS hottest_day
FROM   weather_daily w
WHERE  w.weather_date BETWEEN DATE '2020-01-06' AND DATE '2025-12-31'
GROUP  BY w.site_id, TRUNC(w.weather_date, 'IW')
HAVING COUNT(*) = 7;

-- ---------- 2. the backtest: predict every week of 2025 from earlier data only ----------
CREATE OR REPLACE VIEW v_backtest AS
SELECT t.site_id, t.wk_start,
       t.rain_week   AS actual_rain,
       t.hottest_day AS actual_hot,
       (SELECT AVG(h.rain_week)   FROM v_weekly_weather h
        WHERE  h.site_id = t.site_id AND h.iso_week = t.iso_week AND h.iso_year < t.iso_year) AS seasonal_rain,
       (SELECT AVG(h.hottest_day) FROM v_weekly_weather h
        WHERE  h.site_id = t.site_id AND h.iso_week = t.iso_week AND h.iso_year < t.iso_year) AS seasonal_hot,
       t.moving_rain,
       t.moving_hot
FROM  (SELECT w.*,
              AVG(w.rain_week)   OVER (PARTITION BY w.site_id ORDER BY w.wk_start
                                       ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING) AS moving_rain,
              AVG(w.hottest_day) OVER (PARTITION BY w.site_id ORDER BY w.wk_start
                                       ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING) AS moving_hot
       FROM   v_weekly_weather w) t
WHERE  t.iso_year = 2025;

-- ---------- 3. the score of each method (lower is better) ----------
CREATE OR REPLACE VIEW v_method_accuracy AS
SELECT 'RAIN_MM' AS variable, 'SEASONAL_AVG' AS method,
       ROUND(AVG(ABS(actual_rain - seasonal_rain)), 2) AS mean_abs_error, COUNT(*) AS weeks_tested
FROM   v_backtest
WHERE  actual_rain IS NOT NULL AND seasonal_rain IS NOT NULL AND moving_rain IS NOT NULL
UNION ALL
SELECT 'RAIN_MM', 'MOVING_AVG', ROUND(AVG(ABS(actual_rain - moving_rain)), 2), COUNT(*)
FROM   v_backtest
WHERE  actual_rain IS NOT NULL AND seasonal_rain IS NOT NULL AND moving_rain IS NOT NULL
UNION ALL
SELECT 'TEMP_MAX', 'SEASONAL_AVG', ROUND(AVG(ABS(actual_hot - seasonal_hot)), 2), COUNT(*)
FROM   v_backtest
WHERE  actual_hot IS NOT NULL AND seasonal_hot IS NOT NULL AND moving_hot IS NOT NULL
UNION ALL
SELECT 'TEMP_MAX', 'MOVING_AVG', ROUND(AVG(ABS(actual_hot - moving_hot)), 2), COUNT(*)
FROM   v_backtest
WHERE  actual_hot IS NOT NULL AND seasonal_hot IS NOT NULL AND moving_hot IS NOT NULL;

CREATE OR REPLACE VIEW v_best_method AS
SELECT variable, method, mean_abs_error
FROM  (SELECT a.*, ROW_NUMBER() OVER (PARTITION BY variable ORDER BY mean_abs_error) AS rn
       FROM   v_method_accuracy a)
WHERE  rn = 1;

-- ---------- 4. the forecast procedure ----------
CREATE OR REPLACE PACKAGE pkg_forecast AS
  -- Forecasts the week after the loaded history (both methods), stores it, and raises predicted
  -- heat alerts from the best method. Only an active ADMIN or AGRONOMIST may run it.
  PROCEDURE run_forecast(p_user_id IN NUMBER);
END pkg_forecast;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

  PROCEDURE run_forecast(p_user_id IN NUMBER) IS
    v_target DATE;
    v_week   NUMBER;
    v_year   NUMBER;
    v_n      NUMBER;
    v_best   VARCHAR2(20);
    v_thr    crop_thresholds.threshold_id%TYPE;
    v_limit  crop_thresholds.limit_value%TYPE;
  BEGIN
    pkg_security.require_role(p_user_id, 'ADMIN,AGRONOMIST');

    SELECT MAX(wk_start) + 7 INTO v_target FROM v_weekly_weather;      -- the week after the history
    IF v_target IS NULL THEN
      RAISE_APPLICATION_ERROR(-20060, 'No weekly history is loaded. Run pkg_load.run_load first.');
    END IF;
    v_week := TO_NUMBER(TO_CHAR(v_target, 'IW'));
    v_year := TO_NUMBER(TO_CHAR(v_target, 'IYYY'));

    -- a forecast that already raised alerts must not be redone silently
    SELECT COUNT(*) INTO v_n
    FROM   predictions p JOIN alerts a ON a.prediction_id = p.prediction_id
    WHERE  p.target_date = v_target;
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR(-20061, 'The forecast for the week of ' || TO_CHAR(v_target, 'YYYY-MM-DD') ||
        ' already raised alerts. Reload the data (pkg_load.run_load) to start again.');
    END IF;

    DELETE FROM predictions WHERE target_date = v_target;     -- safe to redo while no alert depends on it

    INSERT INTO predictions (site_id, target_date, variable, method, predicted_value)
    SELECT site_id, v_target, 'RAIN_MM', 'SEASONAL_AVG', ROUND(AVG(rain_week), 2)
    FROM   v_weekly_weather WHERE iso_week = v_week AND iso_year < v_year
    GROUP  BY site_id HAVING AVG(rain_week) IS NOT NULL
    UNION ALL
    SELECT site_id, v_target, 'TEMP_MAX', 'SEASONAL_AVG', ROUND(AVG(hottest_day), 2)
    FROM   v_weekly_weather WHERE iso_week = v_week AND iso_year < v_year
    GROUP  BY site_id HAVING AVG(hottest_day) IS NOT NULL
    UNION ALL
    SELECT site_id, v_target, 'RAIN_MM', 'MOVING_AVG', ROUND(AVG(rain_week), 2)
    FROM  (SELECT w.*, ROW_NUMBER() OVER (PARTITION BY site_id ORDER BY wk_start DESC) AS rn
           FROM   v_weekly_weather w WHERE w.wk_start < v_target)
    WHERE  rn <= 4
    GROUP  BY site_id HAVING AVG(rain_week) IS NOT NULL
    UNION ALL
    SELECT site_id, v_target, 'TEMP_MAX', 'MOVING_AVG', ROUND(AVG(hottest_day), 2)
    FROM  (SELECT w.*, ROW_NUMBER() OVER (PARTITION BY site_id ORDER BY wk_start DESC) AS rn
           FROM   v_weekly_weather w WHERE w.wk_start < v_target)
    WHERE  rn <= 4
    GROUP  BY site_id HAVING AVG(hottest_day) IS NOT NULL;

    -- which method won the backtest for the hottest day?
    BEGIN
      SELECT method INTO v_best FROM v_best_method WHERE variable = 'TEMP_MAX';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20062, 'No backtest result is available to choose a method.');
    END;

    -- predicted heat alerts: the winning method's forecast against the crop's heat limits
    FOR p IN (SELECT pr.prediction_id, pr.site_id, pr.predicted_value, s.crop_id
              FROM   predictions pr JOIN sites s ON s.site_id = pr.site_id
              WHERE  pr.target_date = v_target AND pr.variable = 'TEMP_MAX' AND pr.method = v_best) LOOP
      BEGIN
        SELECT threshold_id, limit_value INTO v_thr, v_limit
        FROM  (SELECT threshold_id, limit_value
               FROM   crop_thresholds
               WHERE  crop_id = p.crop_id AND variable = 'TEMP_MAX' AND direction = 'ABOVE'
               AND    p.predicted_value > limit_value
               ORDER  BY CASE severity WHEN 'CRITICAL' THEN 3 WHEN 'WARNING' THEN 2 ELSE 1 END DESC)
        WHERE ROWNUM = 1;

        -- the alert triggers fill the severity, create the phone tasks and write the audit line
        INSERT INTO alerts (site_id, threshold_id, prediction_id, alert_source, reading_value, detail)
        VALUES (p.site_id, v_thr, p.prediction_id, 'PREDICTED', p.predicted_value,
                'predicted hottest day ' || REPLACE(TO_CHAR(p.predicted_value, 'FM9990.0'), ',', '.')
                || ' C in the week of ' || TO_CHAR(v_target, 'YYYY-MM-DD')
                || ' above ' || REPLACE(TO_CHAR(v_limit, 'FM9990.0'), ',', '.'));
      EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;       -- forecast below every limit: no alert
      END;
    END LOOP;

    COMMIT;
    pkg_security.clear_current_user;
  END run_forecast;

END pkg_forecast;
/

-- ---------- 5. views that show the results ----------
CREATE OR REPLACE VIEW v_forecast_next_week AS
SELECT s.site_code, p.target_date, p.variable, p.method, p.predicted_value,
       CASE WHEN b.method IS NOT NULL THEN 'YES' ELSE 'no' END AS best_method
FROM   predictions p
JOIN   sites s ON s.site_id = p.site_id
LEFT   JOIN v_best_method b ON b.variable = p.variable AND b.method = p.method
WHERE  p.target_date = (SELECT MAX(target_date) FROM predictions);

-- Q4: sites whose predicted rainfall (winning method) is above their own usual wet week
-- (the 90th percentile of their historical weekly totals). An empty result is a valid answer.
CREATE OR REPLACE VIEW v_predicted_wet_sites AS
SELECT s.site_code, p.target_date,
       p.predicted_value AS predicted_rain_mm,
       ROUND(h.p90, 1)   AS usual_wet_week_mm
FROM   predictions p
JOIN   sites s ON s.site_id = p.site_id
JOIN   v_best_method b ON b.variable = 'RAIN_MM' AND b.method = p.method
JOIN  (SELECT site_id, PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY rain_week) AS p90
       FROM   v_weekly_weather WHERE rain_week IS NOT NULL GROUP BY site_id) h ON h.site_id = p.site_id
WHERE  p.variable = 'RAIN_MM'
AND    p.target_date = (SELECT MAX(target_date) FROM predictions)
AND    p.predicted_value > h.p90;

-- CHECK 1: compile errors. EMPTY = good.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- CHECK 2: the weekly series. Expect about 6,180 to 6,240 rows (20 sites x 312 complete weeks, a few dropped).
SELECT COUNT(*) AS weekly_rows, COUNT(DISTINCT site_id) AS sites FROM v_weekly_weather;

-- CHECK 3: THE COMPARISON. 4 rows (2 variables x 2 methods). Lower mean_abs_error wins.
SELECT variable, method, mean_abs_error, weeks_tested FROM v_method_accuracy ORDER BY variable, mean_abs_error;
SELECT variable, method AS winner, mean_abs_error FROM v_best_method ORDER BY variable;

-- THE FORECAST (the demo command)
BEGIN pkg_forecast.run_forecast(2); END;
/

-- CHECK 4: expect 80 rows (20 sites x 2 variables x 2 methods), all for the week of 2025-12-29.
SELECT COUNT(*) AS predictions, MIN(target_date) AS week_start FROM predictions;

-- CHECK 5: the forecast with the winning method marked. First 12 rows.
SELECT * FROM v_forecast_next_week ORDER BY variable, site_code, method FETCH FIRST 12 ROWS ONLY;

-- CHECK 6: alerts raised FROM THE PREDICTION (may be 0 to several, depending on the data).
SELECT a.alert_id, s.site_code, a.severity, a.alert_source, a.detail
FROM   alerts a JOIN sites s ON s.site_id = a.site_id
WHERE  a.alert_source = 'PREDICTED' ORDER BY a.alert_id;

-- CHECK 7 (Q4): predicted unusually wet sites. May be empty (it is the dry season).
SELECT * FROM v_predicted_wet_sites ORDER BY predicted_rain_mm DESC;
