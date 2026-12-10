-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/10_demo.sql
-- Purpose: OPTION B demonstration.  One call per user action, all output in
--          DBMS_OUTPUT / SQL*Plus.  No website is used.
--
-- Run from the project root after loading the CSV into staging:
--     sqlplus WATERLOSS_GUARD/WaterGuard#2026@localhost:1521/XEPDB1 @sql/10_demo.sql
-- ============================================================================

SET DEFINE ON
SET VERIFY OFF
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET PAGESIZE 400
SET LINESIZE 220

DEFINE batch_id = BATCH_AGUAH_3000

PROMPT
PROMPT ####################################################################
PROMPT #            WATERLOSSGUARD - NON-REVENUE WATER MONITOR             #
PROMPT #                 OPTION B PL/SQL INTERFACE DEMO                    #
PROMPT ####################################################################
PROMPT

-- ---------------------------------------------------------------------------
-- 1. Login / role checks and user administration
-- ---------------------------------------------------------------------------
DECLARE
    v_admin    NUMBER;
    v_analyst  NUMBER;
    v_field    NUMBER;
    v_inactive NUMBER;
BEGIN
    SELECT user_id INTO v_admin    FROM sys_users WHERE username = 'belyse.admin';
    SELECT user_id INTO v_analyst  FROM sys_users WHERE username = 'analyst.nrw';
    SELECT user_id INTO v_field    FROM sys_users WHERE username = 'field.ops1';
    SELECT user_id INTO v_inactive FROM sys_users WHERE username = 'inactive.user';

    wlg_app_pkg.show_users(v_admin);
    wlg_app_pkg.show_my_access(v_admin);
    wlg_app_pkg.show_my_access(v_analyst);
    wlg_app_pkg.show_my_access(v_field);
END;
/

-- ---------------------------------------------------------------------------
-- 2. ADMIN: run the ETL, then show the load/reject report
-- ---------------------------------------------------------------------------
DECLARE
    v_admin NUMBER;
BEGIN
    SELECT user_id INTO v_admin FROM sys_users WHERE username = 'belyse.admin';
    wlg_app_pkg.run_etl(v_admin, '&batch_id');
    wlg_app_pkg.show_batch_report(v_admin, '&batch_id');
END;
/

-- ---------------------------------------------------------------------------
-- 3. ANALYST: KPIs and a 12-month trend for the worst zone
-- ---------------------------------------------------------------------------
DECLARE
    v_analyst NUMBER;
    v_zone    VARCHAR2(40);
BEGIN
    SELECT user_id INTO v_analyst FROM sys_users WHERE username = 'analyst.nrw';
    SELECT zone_code INTO v_zone
      FROM (SELECT zone_code FROM vw_zone_kpis ORDER BY avg_loss_pct DESC)
     WHERE ROWNUM = 1;

    wlg_app_pkg.show_kpis(v_analyst, 10);
    wlg_app_pkg.show_zone_trend(v_analyst, v_zone, 12);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No zone data yet. Run the ETL first.');
END;
/

-- ---------------------------------------------------------------------------
-- 4. FIELD OFFICER: active alerts, start and complete an inspection
-- ---------------------------------------------------------------------------
DECLARE
    v_field  NUMBER;
    v_alert  NUMBER;
    v_status VARCHAR2(20);
BEGIN
    SELECT user_id INTO v_field FROM sys_users WHERE username = 'field.ops1';
    SELECT MIN(alert_id) INTO v_alert
      FROM leak_alerts
     WHERE alert_status = 'OPEN';

    IF v_alert IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('No open alerts to inspect.');
        RETURN;
    END IF;

    wlg_app_pkg.show_active_alerts(v_field, 15);
    wlg_app_pkg.start_inspection(v_field, v_alert,
        'Field visit scheduled: possible leak in the meter chamber.');

    SELECT alert_status INTO v_status FROM leak_alerts WHERE alert_id = v_alert;
    DBMS_OUTPUT.PUT_LINE('ALERT ' || v_alert || ' STATUS AFTER START: ' || v_status);

    wlg_app_pkg.complete_inspection(v_field, v_alert,
        'Leaking service connection found; meter chamber full of water.',
        'Pipe joint replaced, chamber drained and pressure tested.');

    SELECT alert_status INTO v_status FROM leak_alerts WHERE alert_id = v_alert;
    DBMS_OUTPUT.PUT_LINE('ALERT ' || v_alert || ' STATUS AFTER COMPLETION: ' || v_status);
END;
/

-- ---------------------------------------------------------------------------
-- 5. FIELD OFFICER: dismiss a false alarm with a reason
-- ---------------------------------------------------------------------------
DECLARE
    v_field NUMBER;
    v_alert NUMBER;
BEGIN
    SELECT user_id INTO v_field FROM sys_users WHERE username = 'field.ops1';
    SELECT MIN(alert_id) INTO v_alert
      FROM leak_alerts
     WHERE alert_status = 'OPEN';

    IF v_alert IS NOT NULL THEN
        wlg_app_pkg.dismiss_alert(v_field, v_alert,
            'Checked on site: zero reading caused by a vacant property, no leak.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No open alert available to dismiss.');
    END IF;
END;
/

-- ---------------------------------------------------------------------------
-- 6. ANALYST: run both forecasting models and compare them
-- ---------------------------------------------------------------------------
DECLARE
    v_analyst NUMBER;
BEGIN
    SELECT user_id INTO v_analyst FROM sys_users WHERE username = 'analyst.nrw';
    wlg_app_pkg.run_forecasts(v_analyst);
    wlg_app_pkg.show_forecasts(v_analyst, 20);
END;
/

-- ---------------------------------------------------------------------------
-- 7. ANALYST: the five proposal questions answered in PL/SQL
-- ---------------------------------------------------------------------------
DECLARE
    v_analyst NUMBER;
BEGIN
    SELECT user_id INTO v_analyst FROM sys_users WHERE username = 'analyst.nrw';
    wlg_app_pkg.show_answers(v_analyst);
END;
/

-- ---------------------------------------------------------------------------
-- 8. SECURITY / BUSINESS-RULE PROOF
-- ---------------------------------------------------------------------------
PROMPT
PROMPT ==================================================================
PROMPT SECURITY AND BUSINESS-RULE TESTS
PROMPT ==================================================================

DECLARE
    v_inactive NUMBER;
BEGIN
    SELECT user_id INTO v_inactive FROM sys_users WHERE username = 'inactive.user';
    BEGIN
        wlg_app_pkg.show_kpis(v_inactive, 3);
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED: inactive account was allowed.');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('BR1 PASS - inactive account blocked: ' || SQLERRM);
    END;
END;
/

DECLARE
    v_field NUMBER;
BEGIN
    SELECT user_id INTO v_field FROM sys_users WHERE username = 'field.ops1';
    BEGIN
        wlg_app_pkg.run_etl(v_field, '&batch_id');
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED: field officer ran the ETL.');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('BR1 PASS - wrong role blocked: ' || SQLERRM);
    END;
END;
/

DECLARE
    v_rec NUMBER;
BEGIN
    SELECT MIN(record_id) INTO v_rec FROM water_records;
    BEGIN
        UPDATE water_records SET billed_vol = -1 WHERE record_id = v_rec;
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED: negative volume accepted.');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('BR2 PASS - negative volume blocked: ' || SQLERRM);
    END;
    ROLLBACK;
END;
/

DECLARE
    v_id NUMBER;
BEGIN
    SELECT MIN(audit_id) INTO v_id FROM audit_log;
    BEGIN
        UPDATE audit_log SET action_type = 'TAMPERED' WHERE audit_id = v_id;
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED: audit history was modified.');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('BR6 PASS - immutable audit blocked: ' || SQLERRM);
    END;
END;
/

-- ---------------------------------------------------------------------------
-- 9. HISTORY AND SUMMARY
-- ---------------------------------------------------------------------------
PROMPT
PROMPT ==================================================================
PROMPT IMMUTABLE HISTORY - LAST 12 EVENTS
PROMPT ==================================================================
COLUMN actor FORMAT A18
COLUMN action FORMAT A18
COLUMN target FORMAT A18
COLUMN event_time FORMAT A19

SELECT * FROM (
    SELECT actor_username AS actor,
           action_type    AS action,
           table_name     AS target,
           record_key     AS record_key,
           TO_CHAR(event_timestamp, 'YYYY-MM-DD HH24:MI:SS') AS event_time
      FROM audit_log
     ORDER BY audit_id DESC
)
WHERE ROWNUM <= 12;

PROMPT
PROMPT ==================================================================
PROMPT SYSTEM SUMMARY
PROMPT ==================================================================
SELECT (SELECT COUNT(*) FROM water_zones)       AS zones,
       (SELECT COUNT(*) FROM water_records)     AS water_records,
       (SELECT COUNT(*) FROM leak_alerts)       AS alerts,
       (SELECT COUNT(*) FROM field_inspections) AS inspections,
       (SELECT COUNT(*) FROM forecast_runs)     AS forecasts,
       (SELECT COUNT(*) FROM etl_rejected_rows) AS rejected_rows,
       (SELECT COUNT(*) FROM audit_log)         AS audit_rows
  FROM dual;

PROMPT
PROMPT Demo complete.  Exit SQL*Plus with:  EXIT
PROMPT
