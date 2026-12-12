SET SERVEROUTPUT ON SIZE UNLIMITED;

-- [STEP 3] Show all 23 tables with PK, FK, and CHECK constraint counts
SELECT * FROM v_constraints_report ORDER BY table_name;

-- [STEP 4] Live ETL load of structured (sites CSV) + unstructured (20 JSON weather files)
EXEC pkg_load.run_load(p_user_id => 1);
SELECT COUNT(*) AS clean_weather_rows FROM weather_daily;
SELECT reason_code, COUNT(*) AS quarantined_rows FROM rejected_rows GROUP BY reason_code;

-- [STEP 5] Break a business rule on purpose -> custom ORA-20xxx error (not raw Oracle error)
-- Attempt to approve an advisory without valid workflow / invalid threshold order:
EXEC pkg_thresholds.update_threshold(p_user_id => 2, p_threshold_id => 1, p_limit_value => 999);

-- [STEP 6] Prove role-based security: User #3 (COOP_MANAGER) tries an ADMIN/AGRONOMIST procedure -> rejected
EXEC pkg_forecast.run_forecast(p_user_id => 3);

-- [STEP 7 & 8] Trigger an alert workflow action & inspect the first 5 rows of AUDIT_LOG (who, what, when)
-- [STEP 7 & 8] Trigger live alert -> Acknowledge -> Show first 5 AUDIT_LOG rows
SELECT t.trigger_name,
       t.table_name,
       t.trigger_type,
       t.triggering_event,
       t.status        AS trigger_state,
       o.status        AS compile_status
FROM   user_triggers t
JOIN   user_objects  o
       ON  o.object_name = t.trigger_name
       AND o.object_type = 'TRIGGER'
ORDER  BY t.table_name, t.trigger_name;

SELECT alert_id, site_id, severity, status, detail FROM alerts ORDER BY alert_id DESC;

SELECT audit_id, table_name, action, changed_by, changed_at, old_value, new_value
FROM   v_audit_log
FETCH FIRST 5 ROWS ONLY;

-- [STEP 10] Show backtest winner & next-week predicted values + predicted alerts
SELECT * FROM v_method_accuracy ORDER BY variable, mean_abs_error;
SELECT * FROM v_forecast_next_week WHERE best_method = 'YES' FETCH FIRST 8 ROWS ONLY;

-- ============

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 1. Insert a live reading (TRUNC(SYSDATE)) exceeding the 32°C critical heat limit
MERGE INTO weather_daily w
USING (SELECT MIN(site_id) AS site_id, TRUNC(SYSDATE) AS dt FROM sites) s
ON (w.site_id = s.site_id AND w.weather_date = s.dt)
WHEN MATCHED THEN
  UPDATE SET temp_max = 38.5, temp_min = 18.0, rain_mm = 0.0, et0_mm = 5.2
WHEN NOT MATCHED THEN
  INSERT (site_id, weather_date, temp_max, temp_min, rain_mm, et0_mm)
  VALUES (s.site_id, s.dt, 38.5, 18.0, 0.0, 5.2);
COMMIT;

-- 2. Confirm the NEW CRITICAL alert & auto-generated phone tasks were created
SELECT alert_id, site_id, alert_source, severity, status, reading_value, detail
FROM   alerts
ORDER  BY alert_id DESC
FETCH FIRST 5 ROWS ONLY;

SELECT task_id, alert_id, assigned_to, task_type, status
FROM   contact_tasks
ORDER  BY task_id DESC
FETCH FIRST 5 ROWS ONLY;


-- 1. BREAK BUSINESS RULE A (Threshold Ordering): Set WATCH limit (threshold_id = 1) above WARNING/CRITICAL
-- Enforced by pkg_thresholds.change_threshold -> raises custom ORA-20xxx error!
EXEC pkg_thresholds.change_threshold(2, 1, 99);

-- 2. BREAK BUSINESS RULE B (Advisory Approval): Try to PUBLISH a DRAFT advisory without APPROVING it first
-- Enforced by trg_advisory_guard -> raises custom ORA-20xxx error!
DECLARE
  v_adv_id NUMBER;
BEGIN
  pkg_advice.create_advisory(2, 21, 'Test advisory skipping approval step');
  SELECT MAX(advisory_id) INTO v_adv_id FROM advisories;
  pkg_advice.publish_advisory(2, v_adv_id);
END;
/

-- 3. BLOCK INACTIVE USER: User #7 (is_active = 'N') tries to run a forecast
-- Enforced by pkg_security.require_role -> raises custom ORA-20xxx access-denied error!
EXEC pkg_forecast.run_forecast(p_user_id => 7);