/* =====================================================================
   File    : 14_triggers.sql             Run as: LFS_OWNER
   Purpose : Automatic actions (the guide asks for at least 4) + history.

   #  Trigger                     Automatic action
   1  trg_respondent_derive       CALCULATED VALUES: youth flag, age group,
                                  income-outlier flag (created in 07_util_pkg.sql)
   2  trg_report_protect          BLOCK UNSAFE CHANGES: an approved report can no
                                  longer be changed or deleted; only allowed
                                  status steps (DRAFT>SUBMITTED>APPROVED/REJECTED)
   3  trg_rejected_protect        BLOCK UNSAFE CHANGES: rejected rows can never be
                                  edited or deleted by hand (proposal BR6)
   4  trg_user_lockout            CALCULATED VALUE + ALERT: after too many failed
                                  logins the account is deactivated and an alert raised
   5  trg_batch_alert             ALERT WHEN A LIMIT IS CROSSED: a load that rejects
                                  more than MAX_REJECT_PCT % of rows raises a warning
   6  trg_audit_user / _param /   HISTORY: who changed what, and when
      _report / _permission
   (Step 7 adds trg_forecast_alert: alert when predicted youth unemployment
    is above YOUTH_UR_ALERT_PCT.)
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 2. Approved reports are final; status may only move forward correctly
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_report_protect
  BEFORE UPDATE OR DELETE ON report
  FOR EACH ROW
BEGIN
  IF DELETING THEN
    IF :OLD.status = 'APPROVED' THEN
      RAISE_APPLICATION_ERROR(-20030, 'An approved report cannot be deleted.');
    END IF;
  ELSIF :OLD.status = 'APPROVED' THEN
    RAISE_APPLICATION_ERROR(-20030, 'An approved report is final and cannot be changed.');
  ELSIF :NEW.status <> :OLD.status
    AND NOT (   (:OLD.status = 'DRAFT'     AND :NEW.status = 'SUBMITTED')
             OR (:OLD.status = 'SUBMITTED' AND :NEW.status IN ('APPROVED', 'REJECTED'))
             OR (:OLD.status = 'REJECTED'  AND :NEW.status = 'SUBMITTED')) THEN
    RAISE_APPLICATION_ERROR(-20030,
      'Report status cannot go from ' || :OLD.status || ' to ' || :NEW.status || '.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 3. Rejected rows are evidence: no manual edit or delete (BR6).
--    Only CLEAN_PKG may replace them while it reloads a year.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_rejected_protect
  BEFORE UPDATE OR DELETE ON rejected_record
  FOR EACH ROW
BEGIN
  IF NOT clean_pkg.g_reloading THEN
    RAISE_APPLICATION_ERROR(-20031,
      'Rejected records are kept as evidence and cannot be changed or deleted.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 4. Too many failed logins -> account deactivated + alert
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_user_lockout
  BEFORE UPDATE OF failed_logins ON app_user
  FOR EACH ROW
BEGIN
  :NEW.updated_at := SYSTIMESTAMP;
  IF :NEW.failed_logins >= util_pkg.get_param('MAX_FAILED_LOGINS') AND :OLD.is_active = 'Y' THEN
    :NEW.is_active := 'N';
    INSERT INTO alert (alert_type, severity, message, source_table, source_id)
    VALUES ('ACCOUNT_LOCKED', 'WARNING',
            'Account "' || :NEW.username || '" was locked after ' || :NEW.failed_logins
            || ' failed logins.', 'APP_USER', :NEW.user_id);
    INSERT INTO audit_log (app_username, event_type, table_name, record_key, old_value, new_value, details)
    VALUES (sec_pkg.current_app_user, 'UPDATE', 'APP_USER', :NEW.username,
            'active=Y', 'active=N', 'Locked automatically after failed logins');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 5. A finished load with too many rejected rows -> warning alert
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_batch_alert
  AFTER UPDATE OF status ON load_batch
  FOR EACH ROW
  WHEN (NEW.status = 'COMPLETED' AND NEW.rows_staged > 0)
DECLARE
  v_pct NUMBER := ROUND(100 * :NEW.rows_rejected / :NEW.rows_staged, 2);
BEGIN
  IF v_pct > util_pkg.get_param('MAX_REJECT_PCT') THEN
    INSERT INTO alert (alert_type, severity, message, source_table, source_id)
    VALUES ('HIGH_REJECT_RATE', 'WARNING',
            'Load of ' || :NEW.survey_year || ' rejected ' || :NEW.rows_rejected || ' rows ('
            || TO_CHAR(v_pct, 'FM990.00') || '%), above the limit of '
            || RTRIM(TO_CHAR(util_pkg.get_param('MAX_REJECT_PCT'), 'FM990.99'), '.') || '%.',
            'LOAD_BATCH', :NEW.batch_id);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 6. HISTORY: one line in AUDIT_LOG per change (who, what, when, before/after)
--    sec_pkg.current_app_user = the website user, or the DB user in SQL Developer
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_user
  AFTER INSERT OR DELETE OR UPDATE OF role_code, is_active, full_name, email ON app_user
  FOR EACH ROW
DECLARE
  -- INSERTING / UPDATING / DELETING work only in PL/SQL, so decide here first
  v_event VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
  v_old   VARCHAR2(100);
  v_new   VARCHAR2(100);
BEGIN
  IF NOT INSERTING THEN v_old := 'role=' || :OLD.role_code || ' active=' || :OLD.is_active; END IF;
  IF NOT DELETING  THEN v_new := 'role=' || :NEW.role_code || ' active=' || :NEW.is_active; END IF;
  IF v_old = v_new THEN RETURN; END IF;   -- nothing really changed: no history line
  INSERT INTO audit_log (app_username, event_type, table_name, record_key, old_value, new_value)
  VALUES (sec_pkg.current_app_user, v_event, 'APP_USER', NVL(:NEW.username, :OLD.username), v_old, v_new);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_param
  AFTER UPDATE ON system_parameter
  FOR EACH ROW
BEGIN
  INSERT INTO audit_log (app_username, event_type, table_name, record_key, old_value, new_value)
  VALUES (sec_pkg.current_app_user, 'UPDATE', 'SYSTEM_PARAMETER', :NEW.param_code,
          TO_CHAR(:OLD.num_value), TO_CHAR(:NEW.num_value));
END;
/

CREATE OR REPLACE TRIGGER trg_audit_report
  AFTER INSERT OR DELETE OR UPDATE ON report
  FOR EACH ROW
DECLARE
  v_event VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
BEGIN
  INSERT INTO audit_log (app_username, event_type, table_name, record_key, old_value, new_value)
  VALUES (sec_pkg.current_app_user, v_event, 'REPORT',
          TO_CHAR(NVL(:NEW.report_id, :OLD.report_id)), :OLD.status, :NEW.status);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_permission
  AFTER INSERT OR DELETE ON role_permission
  FOR EACH ROW
DECLARE
  v_event VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' ELSE 'DELETE' END;
BEGIN
  INSERT INTO audit_log (app_username, event_type, table_name, record_key)
  VALUES (sec_pkg.current_app_user, v_event, 'ROLE_PERMISSION',
          NVL(:NEW.role_code, :OLD.role_code) || ':' || NVL(:NEW.action_code, :OLD.action_code));
END;
/

-- ---------------------------------------------------------------------
-- ALERT_PKG: users see alerts and acknowledge them (role checked)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE alert_pkg AS
  FUNCTION  list_alerts (p_user IN VARCHAR2) RETURN SYS_REFCURSOR;
  PROCEDURE acknowledge (p_user IN VARCHAR2, p_alert_id IN NUMBER);
END alert_pkg;
/

CREATE OR REPLACE PACKAGE BODY alert_pkg AS

  FUNCTION list_alerts (p_user IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'ALERT_VIEW');
    OPEN v_cur FOR
      SELECT alert_id, severity, alert_type, message, status, created_at
      FROM   alert
      ORDER  BY CASE status WHEN 'OPEN' THEN 0 ELSE 1 END, alert_id DESC;
    RETURN v_cur;
  END list_alerts;

  PROCEDURE acknowledge (p_user IN VARCHAR2, p_alert_id IN NUMBER) IS
  BEGIN
    sec_pkg.authorize(p_user, 'ALERT_ACK');
    UPDATE alert
    SET    status = 'ACKNOWLEDGED', ack_by = sec_pkg.user_id_of(p_user), ack_at = SYSTIMESTAMP
    WHERE  alert_id = p_alert_id AND status = 'OPEN';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20032, 'Alert ' || p_alert_id || ' does not exist or is already acknowledged.');
    END IF;
    sec_pkg.log_event('UPDATE', 'ALERT', p_alert_id, 'Alert acknowledged');   -- shows in History
    COMMIT;
  END acknowledge;

END alert_pkg;
/

SHOW ERRORS PACKAGE BODY alert_pkg

GRANT EXECUTE ON alert_pkg TO lfs_app;

-- ---------- verification: all triggers ----------
-- STATUS = switched on/off, VALIDITY = compiled without errors
SELECT t.trigger_name, t.table_name, t.status, o.status AS validity
FROM   user_triggers t JOIN user_objects o ON o.object_name = t.trigger_name
ORDER  BY t.table_name, t.trigger_name;

-- any compile error is listed here (expected: no rows selected)
SELECT name, line, text FROM user_errors ORDER BY name, sequence;
