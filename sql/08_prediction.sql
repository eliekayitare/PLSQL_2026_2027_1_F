-- =====================================================================
-- Food Safe Watch - 08_prediction.sql
-- Run as FOODSAFE (XEPDB1), AFTER 07_views.sql.
--
-- QUESTION 5: What will the average inspection score probably be next month?
--
--   * History : average score per borough per month (view v_monthly_scores).
--               Only months with at least 10 inspections are used, so the
--               COVID months (1 inspection a month) do not distort it.
--   * Method 1: MOVING_AVERAGE - the average of the last 3 months.
--   * Method 2: LINEAR_TREND   - a straight line through the last 6 months,
--                                continued one month ahead.
--   * Compare : both methods "predict" each of the last 6 months we already
--               know; the error is |predicted - real|. The method with the
--               smaller average error (MAE) is used for the real forecast.
--   * Use it  : if the forecast is at or above PREDICT_WARN_SCORE, a
--               PREDICTION_WARNING alert warns inspectors about that borough.
--
-- The data ends in March 2022, so "next month" = April 2022.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------------------------------------------------------------------
-- 1. The warning limit, stored with the other limits (admin can change it).
--    18 = about 2.6 points worse than the average of all inspections (15.4).
--    MERGE = insert it, or update it if it is already there (safe to re-run).
-- ---------------------------------------------------------------------
MERGE INTO score_limits s
USING (SELECT 'PREDICT_WARN_SCORE' AS limit_name FROM dual) x
ON (s.limit_name = x.limit_name)
WHEN NOT MATCHED THEN
  INSERT (limit_name, limit_value, description, updated_by)
  VALUES ('PREDICT_WARN_SCORE', 18,
          'Predicted average score that creates a Prediction Warning', 'SETUP');
COMMIT;

-- =====================================================================
-- 2. VIEW: one row per borough with both methods, their errors and
--    the chosen forecast (used by the report, the notebook and the AI).
--    Created before the package, because the package reads it.
-- =====================================================================
CREATE OR REPLACE VIEW v_q5_prediction AS
WITH err AS (
  SELECT borough_id,
         AVG(CASE WHEN method = 'MOVING_AVERAGE' THEN abs_error END) AS ma_mae,
         AVG(CASE WHEN method = 'LINEAR_TREND'   THEN abs_error END) AS trend_mae
  FROM   predictions
  WHERE  actual_score IS NOT NULL
  GROUP  BY borough_id
), fc AS (
  SELECT borough_id, target_month,
         MAX(CASE WHEN method = 'MOVING_AVERAGE' THEN predicted_score END) AS ma_forecast,
         MAX(CASE WHEN method = 'LINEAR_TREND'   THEN predicted_score END) AS trend_forecast
  FROM   predictions
  WHERE  actual_score IS NULL
  GROUP  BY borough_id, target_month
)
SELECT b.borough_name,
       fc.target_month,
       fc.ma_forecast,
       ROUND(err.ma_mae, 2)    AS ma_mae,
       fc.trend_forecast,
       ROUND(err.trend_mae, 2) AS trend_mae,
       CASE WHEN err.ma_mae <= err.trend_mae THEN 'MOVING_AVERAGE' ELSE 'LINEAR_TREND' END AS best_method,
       CASE WHEN err.ma_mae <= err.trend_mae THEN fc.ma_forecast ELSE fc.trend_forecast END AS best_forecast,
       CASE WHEN (CASE WHEN err.ma_mae <= err.trend_mae THEN fc.ma_forecast ELSE fc.trend_forecast END)
                 >= (SELECT limit_value FROM score_limits WHERE limit_name = 'PREDICT_WARN_SCORE')
            THEN 'Y' ELSE 'N' END AS warning
FROM   fc
JOIN   err ON err.borough_id = fc.borough_id
JOIN   boroughs b ON b.borough_id = fc.borough_id;

-- =====================================================================
-- 3. SPECIFICATION
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_predict AS

  c_min_inspections  CONSTANT PLS_INTEGER := 10;  -- a month needs at least this many
  c_ma_months        CONSTANT PLS_INTEGER := 3;   -- moving average looks back 3 months
  c_trend_months     CONSTANT PLS_INTEGER := 6;   -- trend line uses 6 months
  c_test_months      CONSTANT PLS_INTEGER := 6;   -- methods are compared on 6 known months

  -- Build all predictions, compare the methods, warn if needed (ADMIN only)
  PROCEDURE run_predictions (p_username IN VARCHAR2);

  -- Print the comparison and the forecast
  PROCEDURE print_report;

END pkg_predict;
/

-- =====================================================================
-- 4. BODY
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_predict AS

  -- One borough's history: month i has value g_scores(i) on date g_months(i)
  TYPE t_num_list  IS TABLE OF NUMBER;
  TYPE t_date_list IS TABLE OF DATE;

  g_months  t_date_list;
  g_scores  t_num_list;

  -- ---------------------------------------------------------------
  -- load_history: the usable months of one borough, oldest first
  -- ---------------------------------------------------------------
  PROCEDURE load_history (p_borough IN VARCHAR2) IS
  BEGIN
    SELECT month_start, avg_score
    BULK COLLECT INTO g_months, g_scores
    FROM   v_monthly_scores
    WHERE  borough_name = p_borough
    AND    inspections >= c_min_inspections
    ORDER  BY month_start;
  END load_history;

  -- ---------------------------------------------------------------
  -- METHOD 1: moving average.
  -- Prediction for month p_pos = average of the 3 months before it.
  -- ---------------------------------------------------------------
  FUNCTION moving_average (p_pos IN PLS_INTEGER) RETURN NUMBER IS
    v_sum  NUMBER := 0;
  BEGIN
    FOR i IN p_pos - c_ma_months .. p_pos - 1 LOOP
      v_sum := v_sum + g_scores(i);
    END LOOP;
    RETURN v_sum / c_ma_months;
  END moving_average;

  -- ---------------------------------------------------------------
  -- METHOD 2: linear trend (least squares line).
  -- Takes the 6 months before p_pos as points (x = position, y = score),
  -- finds the straight line closest to them, and reads it at x = p_pos.
  --   slope     = sum((x - avg_x) * (y - avg_y)) / sum((x - avg_x)^2)
  --   intercept = avg_y - slope * avg_x
  -- ---------------------------------------------------------------
  FUNCTION linear_trend (p_pos IN PLS_INTEGER) RETURN NUMBER IS
    v_avg_x  NUMBER := 0;
    v_avg_y  NUMBER := 0;
    v_top    NUMBER := 0;
    v_bottom NUMBER := 0;
    v_slope  NUMBER;
  BEGIN
    FOR i IN p_pos - c_trend_months .. p_pos - 1 LOOP
      v_avg_x := v_avg_x + i;
      v_avg_y := v_avg_y + g_scores(i);
    END LOOP;
    v_avg_x := v_avg_x / c_trend_months;
    v_avg_y := v_avg_y / c_trend_months;

    FOR i IN p_pos - c_trend_months .. p_pos - 1 LOOP
      v_top    := v_top    + (i - v_avg_x) * (g_scores(i) - v_avg_y);
      v_bottom := v_bottom + (i - v_avg_x) * (i - v_avg_x);
    END LOOP;

    v_slope := v_top / v_bottom;
    RETURN v_avg_y + v_slope * (p_pos - v_avg_x);   -- the line, read at p_pos
  END linear_trend;

  -- ---------------------------------------------------------------
  -- save one prediction row
  -- ---------------------------------------------------------------
  PROCEDURE save (p_borough_id IN NUMBER, p_month IN DATE, p_method IN VARCHAR2,
                  p_predicted IN NUMBER, p_actual IN NUMBER) IS
  BEGIN
    INSERT INTO predictions (borough_id, target_month, method,
                             predicted_score, actual_score, abs_error)
    VALUES (p_borough_id, p_month, p_method,
            ROUND(p_predicted, 2), p_actual, ABS(ROUND(p_predicted, 2) - p_actual));
  END save;

  -- ---------------------------------------------------------------
  -- run_predictions
  -- ---------------------------------------------------------------
  PROCEDURE run_predictions (p_username IN VARCHAR2) IS
    v_n          PLS_INTEGER;
    v_next       DATE;
    v_ma         NUMBER;
    v_trend      NUMBER;
    v_mae_ma     NUMBER;
    v_mae_trend  NUMBER;
    v_best       VARCHAR2(20);
    v_forecast   NUMBER;
    v_warn       score_limits.limit_value%TYPE;
  BEGIN
    pkg_security.login(p_username);
    pkg_security.require_role('ADMIN', 'run the predictions');

    SELECT limit_value INTO v_warn FROM score_limits WHERE limit_name = 'PREDICT_WARN_SCORE';

    -- start clean: old predictions and old open prediction warnings
    DELETE FROM predictions;
    DELETE FROM alerts WHERE alert_type = 'PREDICTION_WARNING' AND status = 'OPEN';

    FOR b IN (SELECT borough_id, borough_name FROM boroughs ORDER BY borough_name) LOOP
      load_history(b.borough_name);
      v_n := g_scores.COUNT;

      IF v_n < c_trend_months + c_test_months THEN
        DBMS_OUTPUT.PUT_LINE(b.borough_name || ': not enough history, skipped.');
        CONTINUE;
      END IF;

      -- a) COMPARE: predict each of the last 6 known months, keep the error
      FOR pos IN v_n - c_test_months + 1 .. v_n LOOP
        save(b.borough_id, g_months(pos), 'MOVING_AVERAGE', moving_average(pos), g_scores(pos));
        save(b.borough_id, g_months(pos), 'LINEAR_TREND',   linear_trend(pos),   g_scores(pos));
      END LOOP;

      SELECT AVG(CASE WHEN method = 'MOVING_AVERAGE' THEN abs_error END),
             AVG(CASE WHEN method = 'LINEAR_TREND'   THEN abs_error END)
      INTO   v_mae_ma, v_mae_trend
      FROM   predictions
      WHERE  borough_id = b.borough_id;

      -- b) FORECAST next month with both methods (real value not known yet)
      v_next  := ADD_MONTHS(g_months(v_n), 1);
      v_ma    := moving_average(v_n + 1);
      v_trend := linear_trend(v_n + 1);
      INSERT INTO predictions (borough_id, target_month, method, predicted_score)
      VALUES (b.borough_id, v_next, 'MOVING_AVERAGE', ROUND(v_ma, 2));
      INSERT INTO predictions (borough_id, target_month, method, predicted_score)
      VALUES (b.borough_id, v_next, 'LINEAR_TREND', ROUND(v_trend, 2));

      -- c) CHOOSE the method with the smaller error
      IF v_mae_ma <= v_mae_trend THEN
        v_best := 'MOVING_AVERAGE';  v_forecast := v_ma;
      ELSE
        v_best := 'LINEAR_TREND';    v_forecast := v_trend;
      END IF;

      -- d) USE IT: warn inspectors if the forecast is too high
      IF v_forecast >= v_warn THEN
        INSERT INTO alerts (restaurant_id, inspection_id, alert_type, message)
        VALUES (NULL, NULL, 'PREDICTION_WARNING',
                b.borough_name || ': predicted average score ' || TO_CHAR(ROUND(v_forecast, 1), 'FM990.0')
                || ' for ' || TO_CHAR(v_next, 'Mon YYYY') || ' (' || v_best || ', limit '
                || v_warn || '). Plan extra inspections.');
      END IF;
    END LOOP;

    COMMIT;
    print_report;
  END run_predictions;

  -- ---------------------------------------------------------------
  -- print_report: errors of both methods, the chosen one, the forecast
  -- ---------------------------------------------------------------
  PROCEDURE print_report IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('==================================================================');
    DBMS_OUTPUT.PUT_LINE(' Q5 - PREDICTED AVERAGE INSPECTION SCORE FOR NEXT MONTH');
    DBMS_OUTPUT.PUT_LINE('==================================================================');
    FOR r IN (SELECT * FROM v_q5_prediction ORDER BY borough_name) LOOP
      DBMS_OUTPUT.PUT_LINE(' ' || r.borough_name || ' - ' || TO_CHAR(r.target_month, 'Mon YYYY'));
      DBMS_OUTPUT.PUT_LINE('   Moving average : forecast ' || TO_CHAR(r.ma_forecast, 'FM990.00')
                           || '   error on last 6 months (MAE) ' || TO_CHAR(r.ma_mae, 'FM990.00'));
      DBMS_OUTPUT.PUT_LINE('   Linear trend   : forecast ' || TO_CHAR(r.trend_forecast, 'FM990.00')
                           || '   error on last 6 months (MAE) ' || TO_CHAR(r.trend_mae, 'FM990.00'));
      DBMS_OUTPUT.PUT_LINE('   Better method  : ' || r.best_method || '  ->  predicted '
                           || TO_CHAR(r.best_forecast, 'FM990.00')
                           || CASE WHEN r.warning = 'Y' THEN '   *** WARNING ***' END);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('==================================================================');
  END print_report;

END pkg_predict;
/

-- Compile check: no rows = good
SELECT name, type, line, text FROM user_errors WHERE name = 'PKG_PREDICT' ORDER BY line;

-- =====================================================================
-- 5. RUN IT (as admin1)
-- =====================================================================
EXEC pkg_predict.run_predictions('admin1');

-- The comparison month by month (the "test" on known months)
SELECT b.borough_name, p.target_month, p.method, p.predicted_score, p.actual_score, p.abs_error
FROM   predictions p JOIN boroughs b ON b.borough_id = p.borough_id
WHERE  p.actual_score IS NOT NULL
ORDER  BY b.borough_name, p.target_month, p.method;

-- The answer to Q5. Expected:
--   Bronx         MA 18.26 (MAE 1.78) vs trend 18.27 (MAE 1.88) -> MOVING_AVERAGE 18.26, warning Y
--   Staten Island MA 15.96 (MAE 0.77) vs trend 16.45 (MAE 0.70) -> LINEAR_TREND   16.45, warning N
SELECT * FROM v_q5_prediction;

-- The prediction used in the system: the warning alert
SELECT alert_id, alert_type, status, message FROM alerts WHERE alert_type = 'PREDICTION_WARNING';

-- Only an ADMIN may run it (expect ORA-20001, rule 2)
EXEC pkg_predict.run_predictions('inspector1');
