-- =====================================================================
-- 99_demo.sql  -  script for the recorded demo
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR
-- How to use it while recording: select ONE section (from its PROMPT
-- line down to the next one) and press F5. Only the selected part runs.
-- Sections follow the order of the instructor's sample demo.
-- Lines under a "-- breaks rule" / "-- blocked" comment are SUPPOSED to
-- fail with ORA-20xxx.
-- Note: never put a comment at the END of an EXEC line - SQL Developer
-- then fails with PLS-00103. Comments go on the line above.
-- =====================================================================
SET SERVEROUTPUT ON
SET PAGESIZE 100
SET LINESIZE 200
VARIABLE rc REFCURSOR

-- =====================================================================
PROMPT === 0. BEFORE RECORDING: reset after a rehearsal (do not record this) ===
-- Normal alert limits
EXEC cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 55);
EXEC cm_actions_pkg.set_alert_limit('analyst', 'CERVIX', 45);
-- Close alerts left open by a rehearsal (created under a lower test limit).
-- Alerts cannot be deleted (a trigger forbids it), so they are closed with
-- a comment; section 8 can then create fresh ones again.
BEGIN
  FOR a IN (SELECT a.alert_id FROM alerts a JOIN alert_limits l ON l.cancer_code = a.cancer_code
            WHERE a.status <> 'CLOSED' AND a.mir_limit_pct < l.mir_limit_pct) LOOP
    cm_actions_pkg.close_alert('analyst', a.alert_id, 'Closed after a demo rehearsal (test limit).');
  END LOOP;
END;
/

-- =====================================================================
PROMPT === 4. The tables and their constraints exist ===
-- pk = primary key, fk = foreign keys, chk = named CHECK constraints (ck_...)
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END)                                      AS pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END)                                      AS fk,
       COUNT(CASE WHEN constraint_type = 'C' AND constraint_name NOT LIKE 'SYS%' THEN 1 END) AS chk
FROM   user_constraints
WHERE  table_name NOT LIKE 'BIN$%'
GROUP  BY table_name
ORDER  BY table_name;

-- =====================================================================
PROMPT === 5. Load the real data and show the load report ===
EXEC cm_staging_pkg.stage_all('analyst');
EXEC cm_clean_pkg.clean_all('analyst');

-- A few of the rejected rows, with the reason they were rejected
SELECT b.source_code, r.reason, SUBSTR(r.raw_data, 1, 70) AS raw_data
FROM   rejected_rows r JOIN load_batches b ON b.batch_id = r.batch_id
WHERE  r.batch_id IN (SELECT MAX(batch_id) FROM load_batches GROUP BY source_code)
AND    ROWNUM <= 8;

-- New loads must be approved before health officers can see them
BEGIN
  FOR b IN (SELECT MAX(batch_id) AS batch_id FROM load_batches GROUP BY source_code) LOOP
    cm_actions_pkg.approve_batch('analyst', b.batch_id);
  END LOOP;
END;
/

-- =====================================================================
PROMPT === 6. Break business rules on purpose, then do it correctly ===

-- Rule: the MIR alert limit must be between 1% and 100%
-- breaks rule
EXEC cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 150);
-- correct
EXEC cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 55);

-- Rule: a batch cannot be approved twice
DECLARE v_batch NUMBER;
BEGIN
  SELECT MAX(batch_id) INTO v_batch FROM load_batches WHERE source_code = 'GBD';
  cm_actions_pkg.approve_batch('analyst', v_batch);                 -- breaks rule
END;
/

-- Rule: closing an alert needs a comment
DECLARE v_alert NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v_alert FROM alerts WHERE status = 'OPEN';
  cm_actions_pkg.close_alert('analyst', v_alert, NULL);             -- breaks rule
END;
/
DECLARE v_alert NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v_alert FROM alerts WHERE status = 'OPEN';
  cm_actions_pkg.close_alert('analyst', v_alert, 'Reviewed with the national cancer programme.');  -- correct
END;
/

-- Rule: a health officer must belong to a country
-- (users can never be deleted: after a rehearsal, change officer_uga to a new
--  name in both lines, e.g. officer_uga2, or the second line says "already taken")
-- breaks rule
EXEC cm_actions_pkg.create_user('admin', 'officer_uga', 'Health Officer Uganda', 'OFFICER');
-- correct
EXEC cm_actions_pkg.create_user('admin', 'officer_uga', 'Health Officer Uganda', 'OFFICER', 'UGA');

-- =====================================================================
PROMPT === 7. Inactive accounts and wrong roles are stopped ===
VARIABLE rc REFCURSOR
-- inactive account
EXEC cm_security_pkg.login('officer_old');
-- officer cannot approve
EXEC cm_actions_pkg.approve_batch('officer_rwa', 1);
-- other country
EXEC :rc := cm_report_pkg.get_report('officer_rwa', 'TREND', 'BREAST', 'KEN');
-- allowed: the officer's own country
EXEC :rc := cm_report_pkg.get_report('officer_rwa', 'RANKING');
PRINT rc

-- =====================================================================
PROMPT === 8. Triggers firing (automatic actions) ===

-- 8a. MIR is filled in automatically when the figures change
SELECT country_code, cancer_code, stat_year, deaths_num, incidence_num, mir_pct
FROM   cancer_stats WHERE country_code = 'RWA' AND cancer_code = 'BREAST' AND stat_year = 2023;
UPDATE cancer_stats SET incidence_num = incidence_num + 500
WHERE  country_code = 'RWA' AND cancer_code = 'BREAST' AND stat_year = 2023;
SELECT country_code, cancer_code, stat_year, deaths_num, incidence_num, mir_pct
FROM   cancer_stats WHERE country_code = 'RWA' AND cancer_code = 'BREAST' AND stat_year = 2023;
ROLLBACK;

-- 8b. Deaths can never exceed new cases (blocked by the same trigger)
UPDATE cancer_stats SET deaths_num = incidence_num + 1
WHERE  country_code = 'RWA' AND cancer_code = 'BREAST' AND stat_year = 2023;   -- blocked

-- 8c. Lowering the breast limit to 50% creates new alerts (Rwanda is at about 53%)
SELECT COUNT(*) AS open_breast_alerts_before FROM alerts WHERE cancer_code = 'BREAST' AND status <> 'CLOSED';
EXEC cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 50);
SELECT COUNT(*) AS open_breast_alerts_after FROM alerts WHERE cancer_code = 'BREAST' AND status <> 'CLOSED';
SELECT alert_id, country_code, cancer_code, stat_year, mir_pct, mir_limit_pct, status
FROM   alerts WHERE country_code = 'RWA' AND status <> 'CLOSED';
-- back to the normal limit
EXEC cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 55);

-- 8d. Rejected rows are evidence: they can never be deleted
DELETE FROM rejected_rows WHERE ROWNUM = 1;                          -- blocked

-- 8e. An approved batch is locked
UPDATE load_batches SET rows_loaded = 0 WHERE status = 'APPROVED' AND ROWNUM = 1;   -- blocked

-- 8f. A closed alert can never be reopened
UPDATE alerts SET status = 'OPEN' WHERE status = 'CLOSED' AND ROWNUM = 1;           -- blocked

-- 8g. Users are never deleted, only deactivated
DELETE FROM app_users WHERE username = 'officer_old';                -- blocked

-- All the triggers
SELECT trigger_name, triggering_event, table_name FROM user_triggers ORDER BY table_name;

-- =====================================================================
PROMPT === 9. History: who did what, and when ===
SELECT TO_CHAR(changed_at, 'DD-MON HH24:MI:SS') AS changed_at, changed_by, table_name,
       record_key, column_name, old_value, SUBSTR(new_value, 1, 40) AS new_value
FROM   audit_log
ORDER  BY audit_id DESC
FETCH  FIRST 12 ROWS ONLY;

-- =====================================================================
PROMPT === 11. Prediction: two methods compared, and where it is used ===
SELECT * FROM v_prediction_accuracy ORDER BY cancer, avg_error_pct;
SELECT cancer, year, linear_pred_deaths, moving_avg_pred_deaths
FROM   v_predictions WHERE country_code = 'RWA' AND year IN (2025, 2030) ORDER BY cancer, year;
SELECT warning FROM v_prediction_warnings WHERE country_code = 'RWA';
SELECT COUNT(*) AS warnings_in_total FROM v_prediction_warnings;

-- =====================================================================
PROMPT === 12. The AI account can only read the views ===
SELECT grantee, table_name AS view_name, privilege
FROM   user_tab_privs_made
WHERE  grantee = 'CM_AI'
ORDER  BY table_name;
