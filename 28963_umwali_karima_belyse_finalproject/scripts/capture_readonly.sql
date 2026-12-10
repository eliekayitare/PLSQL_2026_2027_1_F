-- ============================================================================
-- WaterLossGuard - read-only console capture for README screenshots
-- Student: Umwali Karima Belyse (28963)
--
-- This helper is NOT part of the rebuild.  It calls only read-only reports and
-- the security tests that are expected to fail, then rolls back.  It writes the
-- real SQL*Plus output to docs/screenshots_source.txt so render_console.py can
-- turn it into PNG screenshots with current row counts.
--
-- Run from the project root:
--   sqlplus -S WATERLOSS_GUARD/WaterGuard#2026@localhost:1521/XEPDB1 @scripts/capture_readonly.sql
-- ============================================================================

SET DEFINE OFF
SET VERIFY OFF
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET PAGESIZE 400
SET LINESIZE 220
SET FEEDBACK ON
SET AUTOCOMMIT OFF

SPOOL docs/screenshots_source.txt

PROMPT ####################################################################
PROMPT #            WATERLOSSGUARD - NON-REVENUE WATER MONITOR             #
PROMPT #                 OPTION B PL/SQL INTERFACE DEMO                    #
PROMPT ####################################################################
PROMPT
SELECT USER AS connected_user FROM dual;

PROMPT
PROMPT ==================================================================
PROMPT ROLE CHECKS
PROMPT ==================================================================
EXEC WLG_APP_PKG.show_my_access(5);
EXEC WLG_APP_PKG.show_my_access(2);
EXEC WLG_APP_PKG.show_my_access(1);

PROMPT
PROMPT ==================================================================
PROMPT ETL LOAD / REJECT REPORT
PROMPT ==================================================================
EXEC WLG_APP_PKG.show_batch_report(2, 'BATCH_AGUAH_3000');

PROMPT
PROMPT ==================================================================
PROMPT KPIs AND WORST-ZONE TREND
PROMPT ==================================================================
EXEC WLG_APP_PKG.show_kpis(2, 10);
EXEC WLG_APP_PKG.show_zone_trend(2, 'COMERCIAL_IRM', 12);

PROMPT
PROMPT ==================================================================
PROMPT FORECAST COMPARISON - NEXT PERIOD
PROMPT ==================================================================
EXEC WLG_APP_PKG.show_forecasts(2, 20);

PROMPT
PROMPT ==================================================================
PROMPT PROPOSAL QUESTIONS Q1-Q5
PROMPT ==================================================================
EXEC WLG_APP_PKG.show_answers(2);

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
        wlg_app_pkg.run_etl(v_field, 'BATCH_AGUAH_3000');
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

ROLLBACK;

PROMPT
PROMPT ==================================================================
PROMPT VERIFICATION COUNTS
PROMPT ==================================================================
SELECT (SELECT COUNT(*) FROM water_zones)       AS zones,
       (SELECT COUNT(*) FROM water_records)     AS water_records,
       (SELECT COUNT(*) FROM leak_alerts)       AS alerts,
       (SELECT COUNT(*) FROM field_inspections) AS inspections,
       (SELECT COUNT(*) FROM forecast_runs)     AS forecasts,
       (SELECT COUNT(*) FROM etl_rejected_rows) AS rejected_rows,
       (SELECT COUNT(*) FROM audit_log)         AS audit_rows
  FROM dual;

SPOOL OFF
EXIT
