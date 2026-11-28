/* =====================================================================
   File    : 13_test_security.sql        Run as: LFS_OWNER
   Purpose : Show every security and business rule PASSING (allowed) and
             FAILING (blocked with a clear error). Each line says what was
             expected; "OK" means the system behaved as it should.
             Also shows a LIVE business-rule change (youth age 16-30 -> 16-35)
             and puts it back.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

DECLARE
  v_report NUMBER;

  -- run a PL/SQL block; p_expect = NULL means "must succeed",
  -- otherwise the error number it must fail with (e.g. -20003)
  PROCEDURE test (p_label VARCHAR2, p_block VARCHAR2, p_expect NUMBER) IS
  BEGIN
    EXECUTE IMMEDIATE p_block;
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_expect IS NULL THEN 'OK    ' ELSE 'WRONG ' END
                         || RPAD(p_label, 55) || ' -> allowed');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = p_expect THEN 'OK    ' ELSE 'WRONG ' END
                           || RPAD(p_label, 55) || ' -> ' || SUBSTR(SQLERRM, 1, 90));
  END test;
BEGIN
  DBMS_OUTPUT.PUT_LINE('---- 1. who may do what (proposal BR1) ----');
  test('analyst1 views indicators (allowed)',
       q'[BEGIN sec_pkg.authorize('analyst1', 'INDICATOR_VIEW'); END;]', NULL);
  test('officer1 tries to write a report (blocked)',
       q'[BEGIN sec_pkg.authorize('officer1', 'REPORT_CREATE'); END;]', -20003);
  test('analyst2 is INACTIVE (blocked)',
       q'[BEGIN sec_pkg.authorize('analyst2', 'INDICATOR_VIEW'); END;]', -20002);
  test('unknown user "ghost" (blocked)',
       q'[BEGIN sec_pkg.authorize('ghost', 'INDICATOR_VIEW'); END;]', -20001);
  test('analyst1 tries to change a rule (blocked)',
       q'[DECLARE n NUMBER; BEGIN n := admin_pkg.set_parameter('analyst1', 'YOUTH_MAX_AGE', 35); END;]', -20003);

  DBMS_OUTPUT.PUT_LINE('---- 2. login ----');
  test('officer1 with a wrong password (blocked)',
       q'[DECLARE r VARCHAR2(20); BEGIN r := sec_pkg.login('officer1', 'guess'); END;]', -20004);
  test('officer1 with the right password (allowed)',
       q'[DECLARE r VARCHAR2(20); BEGIN r := sec_pkg.login('officer1', 'Officer@123'); END;]', NULL);
  test('analyst2 inactive, right password (blocked)',
       q'[DECLARE r VARCHAR2(20); BEGIN r := sec_pkg.login('analyst2', 'Analyst@123'); END;]', -20002);

  DBMS_OUTPUT.PUT_LINE('---- 3. report approval workflow ----');
  v_report := report_pkg.create_report('analyst1', 'Test report ' || TO_CHAR(SYSDATE, 'HH24:MI:SS'),
                                       'Youth unemployment fell from 26.5% (2021) to 14.7% (2025).', 2, 2025);
  DBMS_OUTPUT.PUT_LINE('OK    analyst1 created report ' || v_report);
  test('admin approves a DRAFT report (blocked)',
       'BEGIN report_pkg.review_report(''admin'', ' || v_report || ', ''APPROVED''); END;', -20021);
  test('analyst1 submits the report (allowed)',
       'BEGIN report_pkg.submit_report(''analyst1'', ' || v_report || '); END;', NULL);
  test('analyst1 approves own report (blocked: role)',
       'BEGIN report_pkg.review_report(''analyst1'', ' || v_report || ', ''APPROVED''); END;', -20003);
  test('admin approves the report (allowed)',
       'BEGIN report_pkg.review_report(''admin'', ' || v_report || ', ''APPROVED'', ''Clear''); END;', NULL);
  test('admin approves it a second time (blocked)',
       'BEGIN report_pkg.review_report(''admin'', ' || v_report || ', ''APPROVED''); END;', -20021);

  DBMS_OUTPUT.PUT_LINE('---- 4. user and rule management ----');
  test('admin deactivates the LAST admin (blocked)',
       q'[BEGIN admin_pkg.set_user_active('admin', 'admin', 'N'); END;]', -20010);
  test('admin creates user "admin" again (blocked)',
       q'[DECLARE n NUMBER; BEGIN n := admin_pkg.create_user('admin', 'admin', 'X', 'x@lfs.rw', 'Pw@12345', 'ADMIN'); END;]', -20012);
  test('youth max age 50, outside 24-35 (blocked)',
       q'[DECLARE n NUMBER; BEGIN n := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 50); END;]', -20011);
END;
/

-- ---- 5. LIVE BUSINESS-RULE CHANGE: youth = 16-35, then back to 16-30 ----
DECLARE
  v_changed NUMBER;
  PROCEDURE show_youth (p_when VARCHAR2) IS
    v_rate NUMBER; v_youth NUMBER;
  BEGIN
    SELECT COUNT(CASE WHEN is_youth = 'Y' THEN 1 END),
           ROUND(100 * SUM(CASE WHEN status_id = 2 AND is_youth = 'Y' THEN survey_weight END)
                     / SUM(CASE WHEN status_id IN (1, 2) AND is_youth = 'Y' THEN survey_weight END), 2)
    INTO   v_youth, v_rate
    FROM   respondent WHERE survey_year = 2024;
    DBMS_OUTPUT.PUT_LINE(RPAD(p_when, 22) || 'youth in 2024: ' || v_youth
                         || '   youth unemployment 2024: ' || v_rate || '%');
  END show_youth;
BEGIN
  DBMS_OUTPUT.PUT_LINE('---- 5. live business-rule change ----');
  show_youth('Youth = 16-30');
  v_changed := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 35);
  DBMS_OUTPUT.PUT_LINE('Admin set YOUTH_MAX_AGE = 35: ' || v_changed || ' respondents became youth');
  show_youth('Youth = 16-35');
  v_changed := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 30);
  DBMS_OUTPUT.PUT_LINE('Admin set YOUTH_MAX_AGE = 30: ' || v_changed || ' respondents changed back');
  show_youth('Youth = 16-30 again');
END;
/

-- ---- 6. HISTORY: the refused attempts and changes were recorded ----
SELECT TO_CHAR(event_time, 'HH24:MI:SS') AS time, app_username, event_type,
       record_key, SUBSTR(details, 1, 60) AS details
FROM   audit_log
ORDER  BY audit_id DESC
FETCH  FIRST 15 ROWS ONLY;

