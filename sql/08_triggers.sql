-- =====================================================================
-- 08_triggers.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (after 07_actions.sql)
--
-- Automatic actions (triggers). Each reacts to a real event:
--
--   1. TRG_CANCER_STATS_CHECK   fills MIR (deaths / cases x 100) whenever
--                               figures are inserted or changed, and BLOCKS
--                               a row where deaths exceed new cases
--   2. TRG_CANCER_STATS_ALERT   creates an alert when a recent MIR is above
--                               the limit for that cancer
--   3. TRG_ALERT_LIMITS_CHANGE  when an analyst changes a limit, checks the
--                               recent figures again and creates new alerts
--   4. TRG_REJECTED_ROWS_KEEP   BLOCKS deleting or editing rejected rows
--                               (bad rows are never lost)
--   5. TRG_ALERTS_STATUS        BLOCKS reopening or changing a CLOSED alert,
--                               and BLOCKS deleting alerts
--   6. TRG_LOAD_BATCHES_LOCK    BLOCKS changing an APPROVED batch
--   7. TRG_APP_USERS_CHANGE     BLOCKS deleting users (deactivate instead)
--
-- History: triggers 2, 3, 5, 6 and 7 also write to AUDIT_LOG who changed
-- what, the old and new value, and when.
--
-- "Recent" = the last 3 years before the current year (2023 onwards in
-- 2026), so old history does not flood the alert list.
-- Errors raised here: ORA-20301 .. ORA-20307.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Helper 1: write one line to the history (audit log)
-- For UPDATE, nothing is written if the value did not really change.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE cm_log_change (
  p_table  IN VARCHAR2, p_key IN VARCHAR2, p_action IN VARCHAR2,
  p_column IN VARCHAR2 DEFAULT NULL,
  p_old    IN VARCHAR2 DEFAULT NULL, p_new IN VARCHAR2 DEFAULT NULL) IS
BEGIN
  IF p_action <> 'UPDATE' OR NVL(p_old, CHR(0)) <> NVL(p_new, CHR(0)) THEN
    INSERT INTO audit_log (table_name, record_key, action, column_name,
                           old_value, new_value, changed_by)
    VALUES (p_table, p_key, p_action, p_column,
            SUBSTR(p_old, 1, 4000), SUBSTR(p_new, 1, 4000),
            cm_security_pkg.current_app_user);
  END IF;
END cm_log_change;
/

-- ---------------------------------------------------------------------
-- Helper 2: create an alert if a recent MIR is above the limit and there
-- is not already an open/acknowledged alert for it.
-- p_limit can be passed in (needed when called from the ALERT_LIMITS
-- trigger, which is not allowed to read its own table).
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE cm_raise_alert (
  p_country_code IN VARCHAR2, p_cancer_code IN VARCHAR2,
  p_year         IN NUMBER,   p_mir_pct     IN NUMBER,
  p_limit_pct    IN NUMBER DEFAULT NULL) IS
  c_recent_years CONSTANT PLS_INTEGER := 3;
  v_limit  NUMBER := p_limit_pct;
  v_active PLS_INTEGER;
BEGIN
  IF p_mir_pct IS NULL OR p_year < EXTRACT(YEAR FROM SYSDATE) - c_recent_years THEN
    RETURN;   -- no MIR, or too old to alert on
  END IF;

  IF v_limit IS NULL THEN
    BEGIN
      SELECT mir_limit_pct INTO v_limit FROM alert_limits WHERE cancer_code = p_cancer_code;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN;   -- no limit set yet for this cancer
    END;
  END IF;

  IF p_mir_pct > v_limit THEN
    SELECT COUNT(*) INTO v_active
    FROM   alerts
    WHERE  country_code = p_country_code AND cancer_code = p_cancer_code
    AND    stat_year = p_year AND status <> 'CLOSED';

    IF v_active = 0 THEN
      INSERT INTO alerts (country_code, cancer_code, stat_year, mir_pct, mir_limit_pct)
      VALUES (p_country_code, p_cancer_code, p_year, p_mir_pct, v_limit);
    END IF;
  END IF;
END cm_raise_alert;
/

-- ---------------------------------------------------------------------
-- 1. Fill MIR, and block deaths > cases (business rule)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cancer_stats_check
  BEFORE INSERT OR UPDATE OF deaths_num, incidence_num ON cancer_stats
  FOR EACH ROW
BEGIN
  IF :NEW.deaths_num > :NEW.incidence_num THEN
    RAISE_APPLICATION_ERROR(-20301,
      'Deaths (' || :NEW.deaths_num || ') cannot exceed new cases (' || :NEW.incidence_num
      || ') for ' || :NEW.country_code || ' / ' || :NEW.cancer_code || ' / ' || :NEW.stat_year || '.');
  END IF;

  :NEW.mir_pct := CASE WHEN :NEW.incidence_num > 0
                       THEN ROUND(:NEW.deaths_num / :NEW.incidence_num * 100, 2)
                  END;
END;
/

-- ---------------------------------------------------------------------
-- 2. Create an alert when MIR crosses the limit (+ history of changes)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cancer_stats_alert
  AFTER INSERT OR UPDATE OF deaths_num, incidence_num, mir_pct ON cancer_stats
  FOR EACH ROW
DECLARE
  v_key VARCHAR2(100) := :NEW.country_code || '/' || :NEW.cancer_code || '/' || :NEW.stat_year;
BEGIN
  cm_raise_alert(:NEW.country_code, :NEW.cancer_code, :NEW.stat_year, :NEW.mir_pct);

  -- history only for real changes to existing figures
  -- (the first load of 3,672 rows is recorded in LOAD_BATCHES instead)
  IF UPDATING THEN
    cm_log_change('CANCER_STATS', v_key, 'UPDATE', 'DEATHS_NUM',
                  TO_CHAR(:OLD.deaths_num), TO_CHAR(:NEW.deaths_num));
    cm_log_change('CANCER_STATS', v_key, 'UPDATE', 'INCIDENCE_NUM',
                  TO_CHAR(:OLD.incidence_num), TO_CHAR(:NEW.incidence_num));
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 3. When a limit is set or changed: re-check recent figures (+ history)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_alert_limits_change
  AFTER INSERT OR UPDATE ON alert_limits
  FOR EACH ROW
BEGIN
  cm_log_change('ALERT_LIMITS', :NEW.cancer_code,
                CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
                'MIR_LIMIT_PCT', TO_CHAR(:OLD.mir_limit_pct), TO_CHAR(:NEW.mir_limit_pct));

  FOR s IN (SELECT country_code, stat_year, mir_pct
            FROM   cancer_stats
            WHERE  cancer_code = :NEW.cancer_code
            AND    mir_pct > :NEW.mir_limit_pct) LOOP
    cm_raise_alert(s.country_code, :NEW.cancer_code, s.stat_year, s.mir_pct, :NEW.mir_limit_pct);
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- 4. Rejected rows are never deleted or changed (business rule)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_rejected_rows_keep
  BEFORE UPDATE OR DELETE ON rejected_rows
  FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20302,
    'Rejected rows are kept as evidence and can never be deleted or changed.');
END;
/

-- ---------------------------------------------------------------------
-- 5. Alerts: a CLOSED alert is final, alerts cannot be reopened or
--    deleted (+ history of status changes)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_alerts_status
  BEFORE UPDATE OR DELETE ON alerts
  FOR EACH ROW
BEGIN
  IF DELETING THEN
    RAISE_APPLICATION_ERROR(-20305, 'Alerts cannot be deleted. Close the alert with a comment instead.');
  END IF;

  IF :OLD.status = 'CLOSED' THEN
    RAISE_APPLICATION_ERROR(-20303, 'Alert ' || :OLD.alert_id || ' is CLOSED and cannot be changed.');
  END IF;
  IF :NEW.status = 'OPEN' AND :OLD.status <> 'OPEN' THEN
    RAISE_APPLICATION_ERROR(-20304, 'Alert ' || :OLD.alert_id || ' cannot be reopened.');
  END IF;

  -- stamp the time automatically if the caller forgot
  IF :NEW.status <> :OLD.status AND :NEW.handled_at IS NULL THEN
    :NEW.handled_at := SYSTIMESTAMP;
  END IF;

  cm_log_change('ALERTS', TO_CHAR(:OLD.alert_id), 'UPDATE', 'STATUS', :OLD.status, :NEW.status);
  cm_log_change('ALERTS', TO_CHAR(:OLD.alert_id), 'UPDATE', 'COMMENT_TEXT', :OLD.comment_text, :NEW.comment_text);
END;
/

-- ---------------------------------------------------------------------
-- 6. An APPROVED batch is locked (+ history of status changes)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_load_batches_lock
  BEFORE UPDATE OR DELETE ON load_batches
  FOR EACH ROW
BEGIN
  IF :OLD.status = 'APPROVED' THEN
    RAISE_APPLICATION_ERROR(-20306,
      'Batch ' || :OLD.batch_id || ' is APPROVED and locked. Load the data again to make a new batch.');
  END IF;
  IF UPDATING THEN
    cm_log_change('LOAD_BATCHES', TO_CHAR(:OLD.batch_id), 'UPDATE', 'STATUS', :OLD.status, :NEW.status);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 7. Users: never deleted; every change to role, country or status is
--    recorded
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_app_users_change
  BEFORE INSERT OR UPDATE OR DELETE ON app_users
  FOR EACH ROW
BEGIN
  IF DELETING THEN
    RAISE_APPLICATION_ERROR(-20307, 'Users are never deleted. Deactivate the account instead.');
  ELSIF INSERTING THEN
    cm_log_change('APP_USERS', :NEW.username, 'INSERT', 'ROLE_CODE', NULL,
                  :NEW.role_code || CASE WHEN :NEW.country_code IS NOT NULL THEN ' / ' || :NEW.country_code END);
  ELSE
    cm_log_change('APP_USERS', :NEW.username, 'UPDATE', 'ROLE_CODE',    :OLD.role_code,    :NEW.role_code);
    cm_log_change('APP_USERS', :NEW.username, 'UPDATE', 'COUNTRY_CODE', :OLD.country_code, :NEW.country_code);
    cm_log_change('APP_USERS', :NEW.username, 'UPDATE', 'IS_ACTIVE',    :OLD.is_active,    :NEW.is_active);
  END IF;
END;
/

-- =====================================================================
-- Apply the triggers to the data already loaded
-- =====================================================================
SET SERVEROUTPUT ON

-- Fill MIR for the 3,672 rows already loaded (trigger 1 does the work)
UPDATE cancer_stats SET incidence_num = incidence_num;
COMMIT;

-- Default limits, chosen from the 2023 data (about the top quarter of
-- countries): breast 55%, cervical 45%. Trigger 3 creates the alerts.
EXEC cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 55);
EXEC cm_actions_pkg.set_alert_limit('analyst', 'CERVIX', 45);

-- =====================================================================
-- Tests
-- =====================================================================
DECLARE
  v_alert_id NUMBER;

  PROCEDURE expect_block (p_label IN VARCHAR2, p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE('NOT BLOCKED (unexpected!) ' || p_label);
    ROLLBACK;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      IF SQLCODE BETWEEN -20999 AND -20000 THEN
        DBMS_OUTPUT.PUT_LINE('BLOCKED ' || p_label || CHR(10) || '        ' || SQLERRM);
      ELSE
        RAISE;
      END IF;
  END expect_block;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- What the triggers produced ---');
  FOR r IN (SELECT cancer_code, COUNT(*) n, MIN(mir_pct) lo, MAX(mir_pct) hi
            FROM   cancer_stats GROUP BY cancer_code ORDER BY cancer_code) LOOP
    DBMS_OUTPUT.PUT_LINE(RPAD(r.cancer_code, 7) || ' MIR filled for ' || r.n
                         || ' rows (from ' || r.lo || '% to ' || r.hi || '%)');
  END LOOP;
  FOR r IN (SELECT cancer_code, COUNT(*) n FROM alerts GROUP BY cancer_code ORDER BY cancer_code) LOOP
    DBMS_OUTPUT.PUT_LINE(RPAD(r.cancer_code, 7) || ' alerts created: ' || r.n);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- An alert is handled, then protected ---');
  SELECT MIN(alert_id) INTO v_alert_id FROM alerts WHERE status = 'OPEN';
  cm_actions_pkg.acknowledge_alert('analyst', v_alert_id, 'Shared with the national cancer programme.');
  cm_actions_pkg.close_alert('analyst', v_alert_id, 'Screening review scheduled for 2027.');

  expect_block('reopen a closed alert',
    'UPDATE alerts SET status = ''OPEN'' WHERE alert_id = ' || v_alert_id);
  expect_block('delete an alert',
    'DELETE FROM alerts WHERE alert_id = ' || v_alert_id);
  expect_block('delete a rejected row',
    'DELETE FROM rejected_rows WHERE ROWNUM = 1');
  expect_block('change an approved batch',
    'UPDATE load_batches SET rows_loaded = 0 WHERE status = ''APPROVED'' AND ROWNUM = 1');
  expect_block('deaths greater than cases',
    'UPDATE cancer_stats SET deaths_num = incidence_num + 1 WHERE ROWNUM = 1');
  expect_block('delete a user',
    'DELETE FROM app_users WHERE username = ''officer_old''');

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Latest history entries ---');
  FOR a IN (SELECT * FROM audit_log ORDER BY audit_id DESC FETCH FIRST 5 ROWS ONLY) LOOP
    DBMS_OUTPUT.PUT_LINE(TO_CHAR(a.changed_at, 'HH24:MI:SS') || ' ' || RPAD(a.changed_by, 15)
      || RPAD(a.table_name, 14) || RPAD(a.record_key, 8) || a.column_name || ': '
      || NVL(a.old_value, '-') || ' -> ' || NVL(a.new_value, '-'));
  END LOOP;
END;
/
