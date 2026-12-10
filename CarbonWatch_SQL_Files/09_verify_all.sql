-- =====================================================
-- FILE   : 09_verify_all.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: End-to-end PL/SQL verification script to test
--          RBAC, inactive account blocking, business-rule
--          exceptions, delete protection, triggers, and views.
-- Run as : LECTURER_USER (after 08_views_and_ai.sql)
-- =====================================================

SET SERVEROUTPUT ON;

DECLARE
    v_msg VARCHAR2(500);
BEGIN
DBMS_OUTPUT.PUT_LINE('--- TEST 1: Inactive account blocked (-20001) ---');
BEGIN
pkg_carbonwatch.run_predictions('INACTIVE_TEST');
DBMS_OUTPUT.PUT_LINE('FAIL: Inactive user was not blocked!');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
END;
DBMS_OUTPUT.PUT_LINE('--- TEST 2: Citizen blocked from Analyst action (-20002) ---');
BEGIN
pkg_carbonwatch.add_emission('CITIZEN_ALINE', 'RWA', 2099, 3.0, 0.2);
DBMS_OUTPUT.PUT_LINE('FAIL: Citizen was allowed to add emission!');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
END;
DBMS_OUTPUT.PUT_LINE('--- TEST 3: Negative CO2 blocked (-20004) ---');
BEGIN
pkg_carbonwatch.add_emission('ANALYST_RWA', 'RWA', 2098, -5.0, 0.1);
DBMS_OUTPUT.PUT_LINE('FAIL: Negative CO2 was allowed!');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
END;
DBMS_OUTPUT.PUT_LINE('--- TEST 4: Duplicate (RWA, 2025) blocked (-20007) ---');
BEGIN
pkg_carbonwatch.add_emission('ANALYST_RWA', 'RWA', 2025, 2.1, 0.15);
DBMS_OUTPUT.PUT_LINE('FAIL: Duplicate record was allowed!');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
END;

DBMS_OUTPUT.PUT_LINE('--- TEST 5: Delete blocked & audited (-20008) ---');
BEGIN
DELETE FROM country_yearly_data WHERE iso_code = 'RWA' AND data_year = 2025;
DBMS_OUTPUT.PUT_LINE('FAIL: Delete was allowed!');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
END;

DBMS_OUTPUT.PUT_LINE('--- TEST 6: Citizen dashboard output ---');
pkg_carbonwatch.print_citizen_dashboard('CITIZEN_ALINE');
END;
/
SELECT * FROM v_data_quality_summary;
SELECT table_name, action_type, record_id, done_by, done_at
FROM audit_log
ORDER BY log_id DESC
FETCH FIRST 10 ROWS ONLY;
