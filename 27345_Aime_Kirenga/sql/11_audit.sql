-- =========================================================
-- 11_audit.sql : history (who did what, and when)
-- Requires: 08_pkg_security.sql (pkg_security.current_user_id)
-- =========================================================

-- 1. Audit package: the one place that writes to AUDIT_LOG
CREATE OR REPLACE PACKAGE pkg_audit AS

  PROCEDURE log_change (p_table     IN VARCHAR2,
                        p_record_id IN NUMBER,
                        p_action    IN VARCHAR2,
                        p_details   IN VARCHAR2,
                        p_old       IN VARCHAR2 DEFAULT NULL,
                        p_new       IN VARCHAR2 DEFAULT NULL);

END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS

  PROCEDURE log_change (p_table     IN VARCHAR2,
                        p_record_id IN NUMBER,
                        p_action    IN VARCHAR2,
    INSERT INTO audit_log
      (table_name, record_id, action, details, old_value, new_value, app_user_id)
    VALUES
      (p_table, p_record_id, p_action, p_details, p_old, p_new,
                        p_details   IN VARCHAR2,
                        p_old       IN VARCHAR2 DEFAULT NULL,
                        p_new       IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
       pkg_security.current_user_id);
  END log_change;

END pkg_audit;
/

-- 2. History triggers

-- Alert limits
CREATE OR REPLACE TRIGGER trg_audit_thresholds
AFTER UPDATE OF aqi_limit ON thresholds
FOR EACH ROW
BEGIN
  pkg_audit.log_change('THRESHOLDS', :NEW.threshold_id, 'UPDATE',
    :NEW.applies_to || ' alert limit changed',
    TO_CHAR(:OLD.aqi_limit), TO_CHAR(:NEW.aqi_limit));
END;
/

-- User accounts
CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OR DELETE ON app_users
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('APP_USERS', :NEW.user_id, 'INSERT',
      'User created: ' || :NEW.full_name);
  ELSIF UPDATING THEN
    IF :OLD.is_active <> :NEW.is_active THEN
      pkg_audit.log_change('APP_USERS', :NEW.user_id, 'UPDATE',
        'Active flag changed for ' || :NEW.full_name, :OLD.is_active, :NEW.is_active);
    END IF;
    IF :OLD.role_id <> :NEW.role_id THEN
      pkg_audit.log_change('APP_USERS', :NEW.user_id, 'UPDATE',
        'Role changed for ' || :NEW.full_name, TO_CHAR(:OLD.role_id), TO_CHAR(:NEW.role_id));
    END IF;
  ELSIF DELETING THEN
    pkg_audit.log_change('APP_USERS', :OLD.user_id, 'DELETE',
      'User deleted: ' || :OLD.full_name);
  END IF;
END;
/

-- Alerts: creation and status changes
CREATE OR REPLACE TRIGGER trg_audit_alerts
AFTER INSERT OR UPDATE OF status ON alerts
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('ALERTS', :NEW.alert_id, 'INSERT',
      'Alert created automatically (AQI ' || :NEW.aqi_value || ')', NULL, :NEW.status);
  ELSE
    pkg_audit.log_change('ALERTS', :NEW.alert_id, 'UPDATE',
      'Alert status changed' ||
      CASE WHEN :NEW.action_note IS NOT NULL THEN ': ' || :NEW.action_note END,
      :OLD.status, :NEW.status);
  END IF;
END;
/

-- Health advisories
CREATE OR REPLACE TRIGGER trg_audit_advisories
AFTER INSERT OR UPDATE OF status ON health_advisories
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('HEALTH_ADVISORIES', :NEW.advisory_id, 'INSERT',
      'Advisory published: ' || SUBSTR(:NEW.message, 1, 200), NULL, :NEW.status);
  ELSE
    pkg_audit.log_change('HEALTH_ADVISORIES', :NEW.advisory_id, 'UPDATE',
      'Advisory status changed', :OLD.status, :NEW.status);
  END IF;
END;
/

-- Subscriptions
CREATE OR REPLACE TRIGGER trg_audit_subscriptions
AFTER INSERT OR DELETE ON subscriptions
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('SUBSCRIPTIONS', :NEW.subscription_id, 'INSERT',
      'User ' || :NEW.user_id || ' subscribed to district ' || :NEW.district_id);
  ELSE
    pkg_audit.log_change('SUBSCRIPTIONS', :OLD.subscription_id, 'DELETE',
      'User ' || :OLD.user_id || ' unsubscribed from district ' || :OLD.district_id);
  END IF;
END;
/