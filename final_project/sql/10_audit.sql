-- =====================================================================
-- 10_audit.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- History: every important change and decision is written to audit_log
-- with WHO did it, WHAT changed (old and new value) and WHEN.
--
-- "Who" is the user id remembered by pkg_security when the person passed their role
-- check. If nobody did (someone edits the table directly), it shows DB:<database user>.
-- v_audit_log adds the username and role next to the id, for readable output.
--
-- Audited: new alerts, alert status changes, alert actions, advisory create and approve/publish
-- (approve and publish are recorded as DECISION), threshold changes, phone-task status changes,
-- and changes to a user's role or active status.
-- Needs (run first): 04_pkg_security and the tables from 01_schema.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_audit AS
  -- Writes one line to the audit log.
  PROCEDURE log_change(p_table IN VARCHAR2, p_record_id IN VARCHAR2, p_action IN VARCHAR2,
                       p_old IN VARCHAR2 DEFAULT NULL, p_new IN VARCHAR2 DEFAULT NULL);
END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS

  -- who is acting right now?
  FUNCTION who RETURN VARCHAR2 IS
    v_id NUMBER := pkg_security.current_user_id;
  BEGIN
    IF v_id IS NULL THEN
      RETURN 'DB:' || SYS_CONTEXT('USERENV', 'SESSION_USER');
    END IF;
    RETURN TO_CHAR(v_id);
  END who;

  PROCEDURE log_change(p_table IN VARCHAR2, p_record_id IN VARCHAR2, p_action IN VARCHAR2,
                       p_old IN VARCHAR2 DEFAULT NULL, p_new IN VARCHAR2 DEFAULT NULL) IS
    v_who VARCHAR2(60);
  BEGIN
    v_who := SUBSTR(who, 1, 60);      -- worked out first: a private function cannot be used inside the INSERT
    INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
    VALUES (p_table, SUBSTR(p_record_id, 1, 60), p_action, p_old, p_new, v_who);
  END log_change;

END pkg_audit;
/

-- ---------- one trigger per audited table ----------

CREATE OR REPLACE TRIGGER trg_audit_alerts
AFTER INSERT OR UPDATE OF status ON alerts
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('ALERTS', :NEW.alert_id, 'INSERT', NULL,
      'site_id=' || :NEW.site_id || '; severity=' || :NEW.severity || '; status=' || :NEW.status
      || '; ' || :NEW.detail);
  ELSE
    pkg_audit.log_change('ALERTS', :NEW.alert_id, 'UPDATE',
      'status=' || :OLD.status, 'status=' || :NEW.status);
  END IF;
END trg_audit_alerts;
/

CREATE OR REPLACE TRIGGER trg_audit_alert_actions
AFTER INSERT ON alert_actions
FOR EACH ROW
BEGIN
  pkg_audit.log_change('ALERT_ACTIONS', :NEW.action_id, 'INSERT', NULL,
    'alert_id=' || :NEW.alert_id || '; action=' || SUBSTR(:NEW.action_taken, 1, 200));
END trg_audit_alert_actions;
/

CREATE OR REPLACE TRIGGER trg_audit_advisories
AFTER INSERT OR UPDATE OF status ON advisories
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('ADVISORIES', :NEW.advisory_id, 'INSERT', NULL,
      'alert_id=' || :NEW.alert_id || '; status=' || :NEW.status);
  ELSE
    -- approving and publishing are decisions, so they are labelled DECISION
    pkg_audit.log_change('ADVISORIES', :NEW.advisory_id, 'DECISION',
      'status=' || :OLD.status,
      'status=' || :NEW.status || '; approved_by=' || :NEW.approved_by);
  END IF;
END trg_audit_advisories;
/

CREATE OR REPLACE TRIGGER trg_audit_thresholds
AFTER UPDATE OF limit_value ON crop_thresholds
FOR EACH ROW
BEGIN
  pkg_audit.log_change('CROP_THRESHOLDS', :NEW.threshold_id, 'UPDATE',
    'limit_value=' || :OLD.limit_value, 'limit_value=' || :NEW.limit_value);
END trg_audit_thresholds;
/

CREATE OR REPLACE TRIGGER trg_audit_tasks
AFTER UPDATE OF status ON contact_tasks
FOR EACH ROW
BEGIN
  pkg_audit.log_change('CONTACT_TASKS', :NEW.task_id, 'UPDATE',
    'status=' || :OLD.status, 'status=' || :NEW.status);
END trg_audit_tasks;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER UPDATE OF status, role_id ON app_users
FOR EACH ROW
BEGIN
  pkg_audit.log_change('APP_USERS', :NEW.user_id, 'UPDATE',
    'status=' || :OLD.status || '; role_id=' || :OLD.role_id,
    'status=' || :NEW.status || '; role_id=' || :NEW.role_id);
END trg_audit_users;
/

-- ---------- readable view of the log: adds username and role ----------
CREATE OR REPLACE VIEW v_audit_log AS
SELECT a.audit_id,
       a.changed_at,
       a.table_name,
       a.record_id,
       a.action,
       a.changed_by,
       u.username  AS changed_by_username,
       r.role_name AS changed_by_role,
       a.old_value,
       a.new_value
FROM   audit_log a
LEFT   JOIN app_users u ON TO_CHAR(u.user_id) = a.changed_by
LEFT   JOIN roles r     ON r.role_id = u.role_id;

-- CHECK 1: compile errors. EMPTY = good.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- CHECK 2: 12 triggers now, all ENABLED (6 from before + 6 audit).
SELECT COUNT(*) AS triggers, COUNT(CASE WHEN status = 'ENABLED' THEN 1 END) AS enabled FROM user_triggers;
