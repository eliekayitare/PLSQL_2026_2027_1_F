/* =====================================================================
   File    : 15_test_triggers.sql        Run as: LFS_OWNER   (about 1 minute)
   Purpose : Show each trigger working, and VIOLATE the protective ones on
             purpose. "OK" = the trigger behaved as it should.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

DECLARE
  v_batch  NUMBER;
  v_report NUMBER;
  v_dummy  NUMBER;
  v_role   VARCHAR2(20);
  r        respondent%ROWTYPE;

  PROCEDURE test (p_label VARCHAR2, p_block VARCHAR2, p_expect NUMBER) IS
  BEGIN
    EXECUTE IMMEDIATE p_block;
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_expect IS NULL THEN 'OK    ' ELSE 'WRONG ' END
                         || RPAD(p_label, 52) || ' -> allowed');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = p_expect THEN 'OK    ' ELSE 'WRONG ' END
                           || RPAD(p_label, 52) || ' -> ' || SUBSTR(SQLERRM, 1, 90));
  END test;
BEGIN
  ---------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('---- Trigger 1: calculated values (trg_respondent_derive) ----');
  SELECT MAX(batch_id) INTO v_batch FROM load_batch WHERE survey_year = 2024;
  -- we give WRONG values on purpose; the trigger must overwrite them
  INSERT INTO respondent (survey_year, source_row_id, batch_id, district_id, sex, age,
                          status_id, survey_weight, monthly_cash_rwf, is_youth, age_group, cash_outlier)
  VALUES (2024, 999999, v_batch, 11, 'M', 22, 1, 1, 4000000, 'N', 'WRONG', 'N');
  SELECT * INTO r FROM respondent WHERE survey_year = 2024 AND source_row_id = 999999;
  DBMS_OUTPUT.PUT_LINE(CASE WHEN r.is_youth = 'Y' AND r.age_group = '21-25' AND r.cash_outlier = 'Y'
                            THEN 'OK    ' ELSE 'WRONG ' END
                       || 'insert age 22, income 4M  -> is_youth=' || r.is_youth
                       || ', age_group=' || r.age_group || ', outlier=' || r.cash_outlier);
  UPDATE respondent SET age = 45 WHERE survey_year = 2024 AND source_row_id = 999999;
  SELECT * INTO r FROM respondent WHERE survey_year = 2024 AND source_row_id = 999999;
  DBMS_OUTPUT.PUT_LINE(CASE WHEN r.is_youth = 'N' AND r.age_group = '41-50' THEN 'OK    ' ELSE 'WRONG ' END
                       || 'update age to 45          -> is_youth=' || r.is_youth
                       || ', age_group=' || r.age_group);
  ROLLBACK;   -- remove the test person

  ---------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('---- Trigger 2: approved reports are final (trg_report_protect) ----');
  SELECT MAX(report_id) INTO v_report FROM report WHERE status = 'APPROVED';
  test('change the title of approved report ' || v_report,
       'UPDATE report SET title = ''hacked'' WHERE report_id = ' || v_report, -20030);
  test('delete approved report ' || v_report,
       'DELETE FROM report WHERE report_id = ' || v_report, -20030);
  v_report := report_pkg.create_report('analyst1', 'Trigger test draft', 'Draft used to test the trigger.');
  test('jump a DRAFT straight to APPROVED',
       'UPDATE report SET status = ''APPROVED'' WHERE report_id = ' || v_report, -20030);
  test('delete a DRAFT report',
       'DELETE FROM report WHERE report_id = ' || v_report, NULL);
  COMMIT;

  ---------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('---- Trigger 3: rejected rows are evidence (trg_rejected_protect) ----');
  test('delete a rejected record by hand',
       'DELETE FROM rejected_record WHERE ROWNUM = 1', -20031);
  test('edit a rejected record by hand',
       'UPDATE rejected_record SET reason_text = ''x'' WHERE ROWNUM = 1', -20031);

  ---------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('---- Trigger 4: lock account after 5 failed logins (trg_user_lockout) ----');
  SELECT COUNT(*) INTO v_dummy FROM app_user WHERE username = 'tester';
  IF v_dummy = 0 THEN
    v_dummy := admin_pkg.create_user('admin', 'tester', 'Trigger Tester', 'tester@lfs.rw', 'Test@123', 'OFFICER');
  END IF;
  admin_pkg.set_user_active('admin', 'tester', 'Y');            -- start active, 0 failures
  FOR i IN 1 .. 5 LOOP
    test('tester wrong password, attempt ' || i,
         q'[DECLARE r VARCHAR2(20); BEGIN r := sec_pkg.login('tester', 'wrong'); END;]', -20004);
  END LOOP;
  test('tester RIGHT password after lockout',
       q'[DECLARE r VARCHAR2(20); BEGIN r := sec_pkg.login('tester', 'Test@123'); END;]', -20002);
  admin_pkg.set_user_active('admin', 'tester', 'Y');            -- admin unlocks
  v_role := sec_pkg.login('tester', 'Test@123');
  DBMS_OUTPUT.PUT_LINE('OK    admin re-activated tester, login works again -> role ' || v_role);

  ---------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('---- Trigger 5: alert when a load rejects too much (trg_batch_alert) ----');
  v_dummy := admin_pkg.set_parameter('admin', 'MAX_REJECT_PCT', 0.1);    -- limit 0.1 %
  v_batch := admin_pkg.load_year('admin', 2020);                         -- 2020 rejects 0.23 %
  v_dummy := admin_pkg.set_parameter('admin', 'MAX_REJECT_PCT', 5);      -- back to 5 %
  SELECT COUNT(*) INTO v_dummy FROM alert
  WHERE  alert_type = 'HIGH_REJECT_RATE' AND source_id = v_batch;
  DBMS_OUTPUT.PUT_LINE(CASE WHEN v_dummy = 1 THEN 'OK    ' ELSE 'WRONG ' END
                       || 'reload 2020 with limit 0.1% -> ' || v_dummy || ' warning alert (batch ' || v_batch || ')');
END;
/

-- ---- alerts created by the triggers ----
SELECT alert_id, severity, alert_type, SUBSTR(message, 1, 90) AS message, status
FROM   alert
ORDER  BY alert_id DESC
FETCH  FIRST 5 ROWS ONLY;

-- ---- Trigger 6: HISTORY - who did what and when ----
SELECT TO_CHAR(event_time, 'HH24:MI:SS') AS time, app_username, event_type, table_name,
       record_key, old_value, new_value
FROM   audit_log
WHERE  table_name IS NOT NULL
ORDER  BY audit_id DESC
FETCH  FIRST 15 ROWS ONLY;
