/* =====================================================================
   File    : 19_forecast_pkg.sql         Run as: LFS_OWNER   (a few seconds)
   Purpose : Q6 - PREDICTION of youth (16-30) unemployment.
             1. V_Q6_SERIES      the yearly youth rate for 3 groups:
                                 all youth, young women, young men
             2. FORECAST_PKG     two methods, a backtest to pick the better
                                 one, and the forecast for the next 2 years
             3. trg_forecast_alert  (trigger 7) ALERT when the chosen
                                 forecast is above YOUTH_UR_ALERT_PCT

   The two methods
     LINEAR : the best straight line through all past years (least squares)
     HOLT   : Holt smoothing with a DAMPED trend. Keeps a "level" and a
              "trend" and updates them every year; recent years count more
              (alpha = 0.8 level, beta = 0.2 trend). The trend is damped
              (phi = 0.8): each year ahead keeps only 80% of the previous
              year's change, so a 5-year forecast slows down instead of
              falling in a straight line.

   Backtest (how we choose)
     Hide the last 3 years (2023-2025), predict them from 2017-2022 only,
     and measure the average miss = MAE (mean absolute error, in points).
     The method with the smaller MAE is chosen (is_selected = 'Y') and its
     forecast is the official one. The MAE is also the honest "+/-" range.
     Forecast: the next 5 years (2026-2030). Only 2026-2028 are covered by
     the backtest; 2029-2030 are a direction, not a tested number.

   Errors : -20050 not enough years to backtest
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------------------------------------------------------------------
-- 1. The yearly series used by the forecast (and by the notebook chart)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q6_series AS
SELECT 'NATIONAL' AS group_type, 'ALL' AS group_value, survey_year, youth_rate FROM v_q1_trend
UNION ALL
SELECT 'SEX', sex, survey_year, youth_rate FROM v_q2_by_sex;

-- ---------------------------------------------------------------------
-- 2. The forecast package
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE forecast_pkg AS
  c_alpha      CONSTANT NUMBER      := 0.8;  -- Holt: weight of the newest year in the level
  c_beta       CONSTANT NUMBER      := 0.2;  -- Holt: weight of the newest change in the trend
  c_phi        CONSTANT NUMBER      := 0.8;  -- Holt: damping, share of the trend kept each year
  c_test_years CONSTANT PLS_INTEGER := 3;    -- backtest: hide the last 3 years
  c_horizon    CONSTANT PLS_INTEGER := 5;    -- forecast 5 years ahead (2026-2030)

  -- backtest both methods, store the forecasts (needs FORECAST_RUN)
  PROCEDURE run_forecast (p_user IN VARCHAR2);
  -- the stored forecasts (needs FORECAST_VIEW)
  FUNCTION  get_forecasts (p_user IN VARCHAR2) RETURN SYS_REFCURSOR;
END forecast_pkg;
/

CREATE OR REPLACE PACKAGE BODY forecast_pkg AS

  TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

  -- value predicted p_h years after the first p_n values of the series
  FUNCTION predict (p_method VARCHAR2, p_val t_num, p_n PLS_INTEGER, p_h PLS_INTEGER) RETURN NUMBER IS
    v_sx NUMBER := 0; v_sy NUMBER := 0; v_sxy NUMBER := 0; v_sxx NUMBER := 0;
    v_slope NUMBER; v_level NUMBER; v_trend NUMBER; v_prev NUMBER; v_damp NUMBER := 0;
  BEGIN
    IF p_method = 'LINEAR' THEN
      -- least-squares line through the points (1, value1) ... (n, value n)
      FOR i IN 1 .. p_n LOOP
        v_sx := v_sx + i;  v_sy := v_sy + p_val(i);  v_sxy := v_sxy + i * p_val(i);  v_sxx := v_sxx + i * i;
      END LOOP;
      v_slope := (p_n * v_sxy - v_sx * v_sy) / (p_n * v_sxx - v_sx * v_sx);
      RETURN (v_sy - v_slope * v_sx) / p_n + v_slope * (p_n + p_h);
    END IF;

    -- HOLT (damped): start with level = first value, trend = first change; update year by year
    v_level := p_val(1);
    v_trend := p_val(2) - p_val(1);
    FOR i IN 2 .. p_n LOOP
      v_prev  := v_level;
      v_level := c_alpha * p_val(i) + (1 - c_alpha) * (v_level + c_phi * v_trend);
      v_trend := c_beta * (v_level - v_prev) + (1 - c_beta) * c_phi * v_trend;
    END LOOP;
    FOR j IN 1 .. p_h LOOP                 -- trend kept: phi + phi^2 + ... + phi^h
      v_damp := v_damp + POWER(c_phi, j);
    END LOOP;
    RETURN v_level + v_damp * v_trend;
  END predict;

  -- average miss when the last c_test_years are hidden and predicted
  FUNCTION backtest_mae (p_method VARCHAR2, p_val t_num) RETURN NUMBER IS
    v_train PLS_INTEGER := p_val.COUNT - c_test_years;
    v_error NUMBER := 0;
  BEGIN
    FOR h IN 1 .. c_test_years LOOP
      v_error := v_error + ABS(predict(p_method, p_val, v_train, h) - p_val(v_train + h));
    END LOOP;
    RETURN ROUND(v_error / c_test_years, 2);
  END backtest_mae;

  PROCEDURE run_forecast (p_user IN VARCHAR2) IS
    TYPE t_names IS TABLE OF VARCHAR2(10);
    v_methods t_names := t_names('LINEAR', 'HOLT');
    v_year    t_num;
    v_val     t_num;
    v_mae     t_num;
    v_best    PLS_INTEGER;   -- 1 = LINEAR, 2 = HOLT
    v_method  VARCHAR2(10);
    v_pred    NUMBER;
    v_target  NUMBER;
    v_err     NUMBER;
    v_sel     CHAR(1);
    v_user_id NUMBER;
    v_rows    PLS_INTEGER := 0;
  BEGIN
    sec_pkg.authorize(p_user, 'FORECAST_RUN');
    v_user_id := sec_pkg.user_id_of(p_user);
    DELETE FROM forecast WHERE indicator_code = 'YOUTH_UR';   -- replace the previous run

    FOR g IN (SELECT DISTINCT group_type, group_value FROM v_q6_series ORDER BY 1, 2) LOOP
      SELECT survey_year, youth_rate BULK COLLECT INTO v_year, v_val
      FROM   v_q6_series
      WHERE  group_type = g.group_type AND group_value = g.group_value
      ORDER  BY survey_year;

      IF v_val.COUNT < c_test_years + 2 THEN
        RAISE_APPLICATION_ERROR(-20050, 'Not enough years to backtest ' || g.group_value || '.');
      END IF;

      FOR m IN 1 .. v_methods.COUNT LOOP
        v_mae(m) := backtest_mae(v_methods(m), v_val);
      END LOOP;
      v_best := CASE WHEN v_mae(1) < v_mae(2) THEN 1 ELSE 2 END;   -- smaller error wins (HOLT on a tie)

      FOR m IN 1 .. v_methods.COUNT LOOP
        FOR h IN 1 .. c_horizon LOOP
          v_method := v_methods(m);
          v_err    := v_mae(m);
          v_sel    := CASE WHEN m = v_best THEN 'Y' ELSE 'N' END;
          v_target := v_year(v_year.COUNT) + h;
          v_pred   := GREATEST(0, LEAST(100, ROUND(predict(v_method, v_val, v_val.COUNT, h), 2)));
          INSERT INTO forecast (indicator_code, group_type, group_value, target_year, method,
                                predicted_value, backtest_mae, is_selected, created_by)
          VALUES ('YOUTH_UR', g.group_type, g.group_value, v_target, v_method,
                  v_pred, v_err, v_sel, v_user_id);
          v_rows := v_rows + 1;
        END LOOP;
      END LOOP;
    END LOOP;

    sec_pkg.log_event('FORECAST', 'FORECAST', 'YOUTH_UR',
                      v_rows || ' forecasts stored (LINEAR and HOLT, backtest on last '
                      || c_test_years || ' years)');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Forecast run by ' || p_user || ': ' || v_rows || ' rows stored.');
  END run_forecast;

  FUNCTION get_forecasts (p_user IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'FORECAST_VIEW');
    OPEN v_cur FOR
      SELECT group_type, group_value, target_year, method, predicted_value, backtest_mae, is_selected
      FROM   forecast
      WHERE  indicator_code = 'YOUTH_UR'
      ORDER  BY group_type, group_value, is_selected DESC, method, target_year;
    RETURN v_cur;
  END get_forecasts;

END forecast_pkg;
/
SHOW ERRORS PACKAGE BODY forecast_pkg

GRANT EXECUTE ON forecast_pkg TO lfs_app;

-- ---------------------------------------------------------------------
-- 3. Trigger 7: alert when the chosen forecast crosses the limit
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_forecast_alert
  AFTER INSERT ON forecast
  FOR EACH ROW
  WHEN (NEW.is_selected = 'Y' AND NEW.indicator_code = 'YOUTH_UR')
DECLARE
  v_limit NUMBER;
  v_msg   alert.message%TYPE;
BEGIN
  -- read the limit fresh (not cached): a change made by the Admin on the website counts at once
  SELECT num_value INTO v_limit FROM system_parameter WHERE param_code = 'YOUTH_UR_ALERT_PCT';
  IF :NEW.predicted_value > v_limit THEN
    v_msg := 'Predicted youth unemployment for '
             || CASE :NEW.group_value WHEN 'ALL' THEN 'all youth' ELSE :NEW.group_value END
             || ' in ' || :NEW.target_year || ' is ' || TO_CHAR(:NEW.predicted_value, 'FM990.00')
             || '% (' || :NEW.method || '), above the limit of '
             || RTRIM(TO_CHAR(v_limit, 'FM990.99'), '.') || '%.';
    -- one open alert per message: re-running the forecast does not repeat it
    INSERT INTO alert (alert_type, severity, message, source_table, source_id)
    SELECT 'FORECAST_ABOVE_LIMIT', 'WARNING', v_msg, 'FORECAST', :NEW.forecast_id
    FROM   dual
    WHERE  NOT EXISTS (SELECT 1 FROM alert WHERE status = 'OPEN' AND message = v_msg);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- Check: everything created and VALID
-- ---------------------------------------------------------------------
COLUMN object_name FORMAT A22
COLUMN object_type FORMAT A13
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('V_Q6_SERIES', 'FORECAST_PKG', 'TRG_FORECAST_ALERT')
ORDER  BY object_name, object_type;

SELECT name, type, line, text FROM user_errors
WHERE  name IN ('FORECAST_PKG', 'TRG_FORECAST_ALERT', 'V_Q6_SERIES');
