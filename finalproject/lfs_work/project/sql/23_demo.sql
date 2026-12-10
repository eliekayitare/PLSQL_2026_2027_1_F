-- =====================================================================
-- File    : 23_demo.sql                 Run as: LFS_OWNER
-- Purpose : The DEMO in SQL Developer, in the order of the instructor's
-- demo guide. Run ONE part at a time: select the lines of the
-- part and press F5 (Run Script). Dbms Output must be ON.
--
-- Part 4   the design exists in Oracle (keys and checks per table)
-- Part 5   load a survey year live + load report + rejected rows
-- Part 6   break business rules on purpose (blocked, then passes)
-- Part 7   inactive account and wrong role, called directly from SQL
-- Part 8   the triggers: list them and make them fire
-- Part 9   the history: who did what, what changed, when
-- Part 11  the prediction: backtest and the stored forecast
-- Part 14  live rule changes (how to answer the instructor's request)
--
-- Safe to re-run: every rule changed here is put back at the end of its part.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- A small helper used by parts 6, 7 and 8: run an action, say BLOCKED or PASSED
CREATE OR REPLACE PROCEDURE demo_try (p_label VARCHAR2, p_block VARCHAR2) IS
BEGIN
  EXECUTE IMMEDIATE p_block;
  DBMS_OUTPUT.PUT_LINE('PASSED   ' || RPAD(p_label, 55));
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('BLOCKED  ' || RPAD(p_label, 55) || ' -> ' || SUBSTR(SQLERRM, 1, 110));
END;
/

-- =====================================================================
-- PART 4 - The design really exists in Oracle
-- One row per table: primary keys, foreign keys, check rules, unique keys.
-- =====================================================================
COLUMN table_name FORMAT A20
SELECT table_name,
       SUM(CASE constraint_type WHEN 'P' THEN 1 ELSE 0 END) AS primary_keys,
       SUM(CASE constraint_type WHEN 'R' THEN 1 ELSE 0 END) AS foreign_keys,
       SUM(CASE WHEN constraint_type = 'C' AND constraint_name NOT LIKE 'SYS\_%' ESCAPE '\'
                THEN 1 ELSE 0 END)                          AS check_rules,
       SUM(CASE constraint_type WHEN 'U' THEN 1 ELSE 0 END) AS unique_keys
FROM   user_constraints
WHERE  table_name IN (SELECT table_name FROM user_tables WHERE table_name NOT LIKE 'EXT\_%' ESCAPE '\')
GROUP  BY ROLLUP (table_name)
ORDER  BY GROUPING(table_name), table_name;
-- Example of a check rule: a user can only be active (Y) or inactive (N)
COLUMN constraint_name FORMAT A16
COLUMN rule FORMAT A60
SELECT constraint_name, search_condition_vc AS rule
FROM   user_constraints
WHERE  table_name = 'APP_USER' AND constraint_type = 'C' AND constraint_name NOT LIKE 'SYS\_%' ESCAPE '\';

-- =====================================================================
-- PART 5 - Load real data in front of the instructor (about 1 minute)
-- CSV file -> external table -> staging (all text, nothing fails)
-- -> clean_pkg: BULK COLLECT 5000 rows at a time, 15 checks, FORALL insert
-- =====================================================================
VARIABLE batch NUMBER
EXEC :batch := admin_pkg.load_year('admin', 2025)

-- The load report: staged = loaded + rejected + excluded
SELECT batch_id, survey_year, rows_staged, rows_loaded, rows_rejected, rows_excluded, balance_check
FROM   v_load_report WHERE batch_id = :batch;

-- Rejected rows grouped by reason
COLUMN reason_code FORMAT A22
COLUMN example_reason FORMAT A70
SELECT reject_category, reason_code, rows_count, example_reason
FROM   v_reject_summary WHERE survey_year = 2025 ORDER BY rows_count DESC;

-- A few rejected rows: never deleted, kept with the reason and the original line
-- (real errors and duplicates first, then rows outside the scope such as children)
COLUMN reason_text FORMAT A60
COLUMN raw_record  FORMAT A60
SELECT reject_category, source_row_id, reason_code, reason_text, SUBSTR(raw_record, 1, 60) AS raw_record
FROM   rejected_record WHERE batch_id = :batch
ORDER  BY CASE reject_category WHEN 'OUT_OF_SCOPE' THEN 2 ELSE 1 END, reject_id
FETCH  FIRST 5 ROWS ONLY;

-- The original data before cleaning (exactly as in the file, as text)
SELECT source_row_id, district_raw, sex_raw, age_raw, status_raw, weight_raw
FROM   stg_lfs_raw WHERE survey_year = 2025 FETCH FIRST 5 ROWS ONLY;

-- =====================================================================
-- PART 6 - Break business rules on purpose: the bad action is BLOCKED,
-- the correct action PASSES. Each rule is enforced inside a package.
-- =====================================================================
VARIABLE rep NUMBER
BEGIN
  DBMS_OUTPUT.PUT_LINE('-- Rule: a business rule must stay in its allowed range (admin_pkg.set_parameter)');
  demo_try('admin sets youth max age to 40 (allowed 24-35)',
           q'[DECLARE n NUMBER; BEGIN n := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 40); END;]');
  demo_try('admin sets youth max age to 35',
           q'[DECLARE n NUMBER; BEGIN n := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 35); END;]');
  demo_try('put it back to 30',
           q'[DECLARE n NUMBER; BEGIN n := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 30); END;]');

  DBMS_OUTPUT.PUT_LINE('-- Rule: a report is reviewed only after it is submitted (report_pkg)');
  :rep := report_pkg.create_report('analyst1', 'Demo report', 'Youth unemployment fell to 14.7% in 2025.', 1, 2025);
  demo_try('admin approves a DRAFT report',
           'BEGIN report_pkg.review_report(''admin'', ' || :rep || ', ''APPROVED'', ''ok''); END;');
  demo_try('analyst1 submits the report',
           'BEGIN report_pkg.submit_report(''analyst1'', ' || :rep || '); END;');
  demo_try('admin approves the SUBMITTED report',
           'BEGIN report_pkg.review_report(''admin'', ' || :rep || ', ''APPROVED'', ''Clear and correct''); END;');

  DBMS_OUTPUT.PUT_LINE('-- Rule: the last active administrator cannot be deactivated (admin_pkg.set_user_active)');
  demo_try('admin deactivates the only admin',
           q'[BEGIN admin_pkg.set_user_active('admin', 'admin', 'N'); END;]');
END;
/

-- =====================================================================
-- PART 7 - Accounts and roles are checked INSIDE PL/SQL
-- (called directly from SQL Developer, no website). Every action calls
-- sec_pkg.authorize first.
-- =====================================================================
BEGIN
  demo_try('analyst2 (INACTIVE account) runs the forecast',
           q'[BEGIN forecast_pkg.run_forecast('analyst2'); END;]');
  demo_try('officer1 (role OFFICER) loads survey data',
           q'[DECLARE b NUMBER; BEGIN b := admin_pkg.load_year('officer1', 2025); END;]');
  demo_try('officer1 (role OFFICER) approves a report',
           q'[BEGIN report_pkg.review_report('officer1', 1, 'APPROVED', 'x'); END;]');
  demo_try('analyst1 (active ANALYST) runs the forecast',
           q'[BEGIN forecast_pkg.run_forecast('analyst1'); END;]');
END;
/

-- =====================================================================
-- PART 8 - The triggers (10): list them, then make them fire
-- =====================================================================
COLUMN trigger_name FORMAT A24
COLUMN table_name   FORMAT A18
COLUMN fires_on     FORMAT A40
SELECT trigger_name, table_name, trigger_type || ' ' || triggering_event AS fires_on, status
FROM   user_triggers ORDER BY table_name, trigger_name;

BEGIN
  DBMS_OUTPUT.PUT_LINE('-- trg_report_protect: an approved report is final');
  demo_try('change the title of the approved report',
           'UPDATE report SET title = ''changed'' WHERE report_id = ' || :rep);
  demo_try('delete the approved report', 'DELETE FROM report WHERE report_id = ' || :rep);
  DBMS_OUTPUT.PUT_LINE('-- trg_rejected_protect: rejected rows are evidence, never deleted by hand');
  demo_try('delete the rejected rows', 'DELETE FROM rejected_record');
  ROLLBACK;
END;
/

-- trg_forecast_alert: lower the alert limit to 15%, run the forecast, an alert appears by itself
DECLARE n NUMBER;
BEGIN
  n := admin_pkg.set_parameter('admin', 'YOUTH_UR_ALERT_PCT', 15);
  forecast_pkg.run_forecast('analyst1');
  n := admin_pkg.set_parameter('admin', 'YOUTH_UR_ALERT_PCT', 20);      -- back to the real rule
  forecast_pkg.run_forecast('analyst1');
END;
/
COLUMN message FORMAT A90
SELECT alert_id, alert_type, severity, status, message
FROM   alert ORDER BY alert_id DESC FETCH FIRST 5 ROWS ONLY;

-- =====================================================================
-- PART 9 - The history: who did what, what changed, and when
-- app_username is the APPLICATION user (admin, analyst1...), not LFS_OWNER
-- =====================================================================
COLUMN app_username FORMAT A10
COLUMN event_type   FORMAT A14
COLUMN what         FORMAT A70
SELECT TO_CHAR(event_time, 'DD-MON HH24:MI:SS') AS event_time, app_username, event_type,
       CASE WHEN old_value IS NOT NULL THEN table_name || ' ' || record_key || ': ' || old_value || ' -> ' || new_value
            WHEN details   IS NOT NULL THEN SUBSTR(details, 1, 70)
            ELSE table_name || ' ' || record_key || ' created' || NVL2(new_value, ': ' || new_value, '')
       END AS what
FROM   audit_log ORDER BY audit_id DESC FETCH FIRST 20 ROWS ONLY;

-- =====================================================================
-- PART 11 - The prediction: two methods on the same test years (2023-2025),
-- the smaller average error (MAE) wins; the forecast is stored in Oracle.
-- Used by: trg_forecast_alert (alert above the limit), the website
-- Forecast page, the AI answers, and the Q6 measure in the notebook.
-- =====================================================================
COLUMN group_value FORMAT A8  HEADING 'Group'
COLUMN method      FORMAT A7  HEADING 'Method'
COLUMN is_selected FORMAT A6  HEADING 'Chosen'
SELECT group_value, method, backtest_mae, is_selected FROM v_ai_backtest ORDER BY group_value, method;
SELECT group_value, target_year, method, predicted_value, backtest_mae
FROM   v_ai_forecast ORDER BY group_value, target_year;

-- =====================================================================
-- PART 14 - Live rule change: how to answer the instructor
-- Most rules are ROWS in SYSTEM_PARAMETER: change them live, no recompiling.
-- Uncomment ONE line, run it, then show the effect.
-- ---------------------------------------------------------------------
-- -- Youth = 16-35 instead of 16-30 (about 51,600 respondents recalculated by trigger 1):
-- --   VARIABLE n NUMBER
-- --   EXEC :n := admin_pkg.set_parameter('admin', 'YOUTH_MAX_AGE', 35)      (or on the website)
-- --   PRINT n
-- --   SELECT survey_year, youth_rate FROM v_q1_trend;          ... then put it back to 30
-- -- Alert limit 20% -> 15%:            set_parameter('admin', 'YOUTH_UR_ALERT_PCT', 15)   (same EXEC :n := ... form)
-- -- Lock after 3 wrong passwords:      set_parameter('admin', 'MAX_FAILED_LOGINS', 3)
-- -- Reject-rate alert 5% -> 1%:        set_parameter('admin', 'MAX_REJECT_PCT', 1)
-- Rules that are CONSTANTS in code (change, then re-run the file to recompile):
-- -- Forecast 3 years instead of 5:    19_forecast_pkg.sql  c_horizon := 3
-- -- Holt damping 0.8 -> 0.9:           19_forecast_pkg.sql  c_phi     := 0.9
-- -- Backtest on the last 2 years:      19_forecast_pkg.sql  c_test_years := 2
-- =====================================================================