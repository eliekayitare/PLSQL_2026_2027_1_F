/* =====================================================================
   File    : 20_test_forecast.sql        Run as: LFS_OWNER   (a few seconds)
   Purpose : Q6 - run the prediction, show the backtest and the forecast,
             answer Q6 in plain words, then test the rules and trigger 7.
             "OK" = the system behaved as it should.
   Safe to re-run.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ---- 1. Run the prediction (as the analyst, who has FORECAST_RUN) ----
EXEC forecast_pkg.run_forecast('analyst1')

-- ---- 2. Backtest: predict 2023-2025 from 2017-2022, average miss (MAE) ----
COLUMN grp    FORMAT A10 HEADING 'Group'
COLUMN method FORMAT A7  HEADING 'Method'
SELECT group_value AS grp, method, backtest_mae AS "MAE (points)", is_selected AS "Chosen"
FROM   forecast
WHERE  indicator_code = 'YOUTH_UR'
AND    target_year = (SELECT MIN(target_year) FROM forecast WHERE indicator_code = 'YOUTH_UR')
ORDER  BY group_type, group_value, method;

-- ---- 3. The forecast of the chosen method, with its +/- range ----
SELECT group_value AS grp, target_year AS "Year", method,
       predicted_value AS "Forecast %",
       GREATEST(0, predicted_value - backtest_mae) AS "Low %",
       predicted_value + backtest_mae               AS "High %"
FROM   forecast
WHERE  indicator_code = 'YOUTH_UR' AND is_selected = 'Y'
ORDER  BY group_type, group_value, target_year;

-- ---- 4. Q6 in plain words ----
DECLARE
  v_last  NUMBER;  v_rate NUMBER;
  f1 forecast%ROWTYPE;  f2 forecast%ROWTYPE;
  v_other forecast.backtest_mae%TYPE;
  v_limit NUMBER;
  v_h     NUMBER := forecast_pkg.c_horizon;
BEGIN
  SELECT MAX(survey_year) INTO v_last FROM v_q1_trend;
  SELECT youth_rate INTO v_rate FROM v_q1_trend WHERE survey_year = v_last;
  SELECT * INTO f1 FROM forecast WHERE indicator_code = 'YOUTH_UR' AND group_value = 'ALL'
                                   AND is_selected = 'Y' AND target_year = v_last + 1;
  SELECT * INTO f2 FROM forecast WHERE indicator_code = 'YOUTH_UR' AND group_value = 'ALL'
                                   AND is_selected = 'Y' AND target_year = v_last + v_h;
  SELECT MIN(backtest_mae) INTO v_other FROM forecast
  WHERE  indicator_code = 'YOUTH_UR' AND group_value = 'ALL' AND is_selected = 'N';
  SELECT num_value INTO v_limit FROM system_parameter WHERE param_code = 'YOUTH_UR_ALERT_PCT';

  DBMS_OUTPUT.PUT_LINE('Q6a. Better method in the backtest: ' || f1.method || ' (average miss '
                       || f1.backtest_mae || ' points, the other method ' || v_other || ').');
  DBMS_OUTPUT.PUT_LINE('Q6b. Youth unemployment was ' || v_rate || '% in ' || v_last
                       || '; it is predicted at ' || f1.predicted_value || '% in ' || f1.target_year
                       || ', going to ' || f2.predicted_value || '% in ' || f2.target_year
                       || ' (+/- ' || f1.backtest_mae || ' points).');
  SELECT MAX(predicted_value) INTO v_rate FROM forecast
  WHERE  indicator_code = 'YOUTH_UR' AND group_value = 'ALL' AND is_selected = 'Y';
  DBMS_OUTPUT.PUT_LINE('Q6c. ' || CASE WHEN v_rate > v_limit THEN 'Above' ELSE 'Below' END
                       || ' the alert limit of ' || v_limit || '% in every year. The backtest covers 3 years'
                       || ' ahead; the later years and any new shock (like 2020-2021) are not tested,'
                       || ' so use them as a direction.');
END;
/

-- ---- 5. Rules and trigger 7 ----
DECLARE
  v_dummy NUMBER;
  v_alert alert%ROWTYPE;

  PROCEDURE test (p_label VARCHAR2, p_block VARCHAR2, p_expect NUMBER) IS
  BEGIN
    EXECUTE IMMEDIATE p_block;
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_expect IS NULL THEN 'OK    ' ELSE 'WRONG ' END
                         || RPAD(p_label, 48) || ' -> allowed');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = p_expect THEN 'OK    ' ELSE 'WRONG ' END
                           || RPAD(p_label, 48) || ' -> ' || SUBSTR(SQLERRM, 1, 90));
  END test;

  FUNCTION open_alerts RETURN NUMBER IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM alert WHERE alert_type = 'FORECAST_ABOVE_LIMIT' AND status = 'OPEN';
    RETURN v_n;
  END open_alerts;
BEGIN
  DBMS_OUTPUT.PUT_LINE('---- Permissions ----');
  test('officer1 runs the forecast (not allowed)',
       q'[BEGIN forecast_pkg.run_forecast('officer1'); END;]', -20003);
  test('officer1 views the forecast (allowed)',
       q'[DECLARE c SYS_REFCURSOR; BEGIN c := forecast_pkg.get_forecasts('officer1'); CLOSE c; END;]', NULL);

  DBMS_OUTPUT.PUT_LINE('---- Constraint ----');
  test('type a forecast of 150% by hand',
       q'[INSERT INTO forecast (indicator_code, group_type, group_value, target_year, method,
                                predicted_value, created_by)
          VALUES ('YOUTH_UR', 'NATIONAL', 'TEST', 2030, 'LINEAR', 150,
                  (SELECT user_id FROM app_user WHERE username = 'admin'))]', -2290);

  DBMS_OUTPUT.PUT_LINE('---- Trigger 7: alert when the forecast is above the limit (trg_forecast_alert) ----');
  -- start clean: acknowledge forecast alerts left by an earlier run of this test
  FOR a IN (SELECT alert_id FROM alert WHERE alert_type = 'FORECAST_ABOVE_LIMIT' AND status = 'OPEN') LOOP
    alert_pkg.acknowledge('admin', a.alert_id);
  END LOOP;
  forecast_pkg.run_forecast('analyst1');

  DBMS_OUTPUT.PUT_LINE(CASE WHEN open_alerts = 0 THEN 'OK    ' ELSE 'WRONG ' END
                       || 'limit 20%: every chosen forecast is below it  -> ' || open_alerts || ' alert');

  v_dummy := admin_pkg.set_parameter('admin', 'YOUTH_UR_ALERT_PCT', 15);    -- admin lowers the limit
  forecast_pkg.run_forecast('analyst1');
  DBMS_OUTPUT.PUT_LINE(CASE WHEN open_alerts >= 1 THEN 'OK    ' ELSE 'WRONG ' END
                       || 'limit 15%: forecast run again                 -> ' || open_alerts || ' alert(s)');
  SELECT * INTO v_alert FROM alert
  WHERE  alert_type = 'FORECAST_ABOVE_LIMIT' AND status = 'OPEN'
  ORDER  BY alert_id DESC FETCH FIRST 1 ROW ONLY;
  DBMS_OUTPUT.PUT_LINE('      ' || v_alert.message);

  v_dummy := open_alerts;
  forecast_pkg.run_forecast('analyst1');
  DBMS_OUTPUT.PUT_LINE(CASE WHEN open_alerts = v_dummy THEN 'OK    ' ELSE 'WRONG ' END
                       || 'same forecast run a 3rd time: no duplicate     -> ' || open_alerts || ' alert(s)');

  v_dummy := admin_pkg.set_parameter('admin', 'YOUTH_UR_ALERT_PCT', 20);    -- back to the real rule
  forecast_pkg.run_forecast('analyst1');
  DBMS_OUTPUT.PUT_LINE('OK    limit back to 20%, forecast stored again');
END;
/

-- ---- 6. History: who ran the forecast and changed the rule, and when ----
SELECT TO_CHAR(event_time, 'HH24:MI:SS') AS time, app_username, event_type,
       SUBSTR(details, 1, 80) AS details
FROM   audit_log
WHERE  event_type IN ('FORECAST', 'PARAM_CHANGE')
ORDER  BY audit_id DESC
FETCH  FIRST 6 ROWS ONLY;
