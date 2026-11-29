-- pkg_audit: one place that writes the history. Triggers: automatic actions + rule 6 guard.

CREATE OR REPLACE PACKAGE pkg_audit AS
  PROCEDURE log_change(p_table IN VARCHAR2, p_record IN VARCHAR2, p_action IN VARCHAR2,
                       p_old IN VARCHAR2, p_new IN VARCHAR2, p_who IN VARCHAR2 DEFAULT NULL);
END pkg_audit;
/
CREATE OR REPLACE PACKAGE BODY pkg_audit AS
  -- log_change: adds one row to audit_log (who, what changed, when).
  -- Part of the caller's transaction, so a rollback also removes the history row.
  PROCEDURE log_change(p_table IN VARCHAR2, p_record IN VARCHAR2, p_action IN VARCHAR2,
                       p_old IN VARCHAR2, p_new IN VARCHAR2, p_who IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
    VALUES (p_table, p_record, p_action, SUBSTR(p_old,1,4000), SUBSTR(p_new,1,4000),
            NVL(p_who, SYS_CONTEXT('USERENV','SESSION_USER')));
  END log_change;
END pkg_audit;
/

-- TRIGGER 1 (rule 5): protected-species sighting -> alert, automatically
CREATE OR REPLACE TRIGGER trg_sightings_alert
AFTER INSERT ON sightings FOR EACH ROW
DECLARE
  l_pid protected_species.protected_id%TYPE;
BEGIN
  BEGIN
    SELECT protected_id INTO l_pid
      FROM protected_species
     WHERE species_id = :NEW.species_id AND is_active = 'Y';
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN;      
  END;
  INSERT INTO alerts (sighting_id, protected_id, area_id)
  VALUES (:NEW.sighting_id, l_pid, :NEW.area_id);
END trg_sightings_alert;
/

-- TRIGGER 2: new alert -> notify every ACTIVE Ranger/Officer
CREATE OR REPLACE TRIGGER trg_alerts_notify
AFTER INSERT ON alerts FOR EACH ROW
DECLARE
  l_msg  VARCHAR2(500);
  l_area VARCHAR2(200);
BEGIN
  SELECT 'Protected species alert ' || :NEW.alert_id || ': ' || sp.scientific_name
         || ' (' || p.category_code || ')'
    INTO l_msg
    FROM protected_species p JOIN species sp ON sp.species_id = p.species_id
   WHERE p.protected_id = :NEW.protected_id;
  BEGIN
    SELECT NVL(province, area_name) INTO l_area FROM areas WHERE area_id = :NEW.area_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_area := 'unknown area';
  END;
  l_msg := l_msg || ' sighted in ' || l_area;

  INSERT INTO notifications (alert_id, user_id, message)
  SELECT :NEW.alert_id, u.user_id, l_msg
    FROM app_users u JOIN roles r ON r.role_id = u.role_id
   WHERE r.role_name = 'RANGER_OFFICER' AND u.is_active = 'Y';
END trg_alerts_notify;
/

-- TRIGGER 3 (rule 6): blocks resolving an alert unless an ACTIVE Ranger/Officer does it
CREATE OR REPLACE TRIGGER trg_alerts_guard
BEFORE UPDATE ON alerts FOR EACH ROW
DECLARE
  l_role   roles.role_name%TYPE;
  l_active app_users.is_active%TYPE;
BEGIN
  IF :OLD.alert_status <> 'OPEN' THEN
    RAISE_APPLICATION_ERROR(-20151, 'Alert ' || :OLD.alert_id || ' is already '
                            || :OLD.alert_status || ' and cannot be changed');
  END IF;
  IF :NEW.alert_status <> 'OPEN' THEN
    IF :NEW.resolved_by IS NULL THEN
      RAISE_APPLICATION_ERROR(-20003, 'Access denied: an alert can only be resolved by a named Ranger/Officer');
    END IF;
    BEGIN
      SELECT r.role_name, u.is_active INTO l_role, l_active
        FROM app_users u JOIN roles r ON r.role_id = u.role_id
       WHERE u.user_id = :NEW.resolved_by;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'User id ' || :NEW.resolved_by || ' does not exist');
    END;
    IF l_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20002, 'Account is inactive and cannot perform any action');
    END IF;
    IF l_role <> 'RANGER_OFFICER' THEN
      RAISE_APPLICATION_ERROR(-20003, 'Access denied: role ' || l_role
                              || ' cannot confirm or dismiss alerts (allowed: RANGER_OFFICER)');
    END IF;
  END IF;
END trg_alerts_guard;
/

-- TRIGGER 4: fills a value automatically: a sighting without an area gets 'UNKNOWN AREA'
CREATE OR REPLACE TRIGGER trg_sightings_area
BEFORE INSERT ON sightings FOR EACH ROW
WHEN (NEW.area_id IS NULL)
BEGIN
  SELECT area_id INTO :NEW.area_id FROM areas WHERE area_name = 'UNKNOWN AREA';
EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
END trg_sightings_area;
/

-- AUDIT TRIGGERS (history: who, what changed, when)
CREATE OR REPLACE TRIGGER trg_audit_alerts
AFTER INSERT OR UPDATE OR DELETE ON alerts FOR EACH ROW
DECLARE
  l_who app_users.username%TYPE;
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('ALERTS', :NEW.alert_id, 'INSERT', NULL,
      'status=' || :NEW.alert_status || ', sighting=' || :NEW.sighting_id
      || ', protected=' || :NEW.protected_id);
  ELSIF UPDATING THEN
    BEGIN
      SELECT username INTO l_who FROM app_users WHERE user_id = :NEW.resolved_by;
    EXCEPTION WHEN NO_DATA_FOUND THEN l_who := NULL;
    END;
    pkg_audit.log_change('ALERTS', :NEW.alert_id, 'UPDATE',
      'status=' || :OLD.alert_status,
      'status=' || :NEW.alert_status || ', resolved_by=' || :NEW.resolved_by, l_who);
  ELSE
    pkg_audit.log_change('ALERTS', :OLD.alert_id, 'DELETE',
      'status=' || :OLD.alert_status || ', sighting=' || :OLD.sighting_id, NULL);
  END IF;
END trg_audit_alerts;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OR DELETE ON app_users FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('APP_USERS', :NEW.user_id, 'INSERT', NULL,
      'username=' || :NEW.username || ', role=' || :NEW.role_id || ', active=' || :NEW.is_active);
  ELSIF UPDATING THEN
    pkg_audit.log_change('APP_USERS', :NEW.user_id, 'UPDATE',
      'username=' || :OLD.username || ', role=' || :OLD.role_id || ', active=' || :OLD.is_active,
      'username=' || :NEW.username || ', role=' || :NEW.role_id || ', active=' || :NEW.is_active);
  ELSE
    pkg_audit.log_change('APP_USERS', :OLD.user_id, 'DELETE',
      'username=' || :OLD.username || ', role=' || :OLD.role_id || ', active=' || :OLD.is_active, NULL);
  END IF;
END trg_audit_users;
/

CREATE OR REPLACE TRIGGER trg_audit_protected
AFTER INSERT OR UPDATE OR DELETE ON protected_species FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('PROTECTED_SPECIES', :NEW.protected_id, 'INSERT', NULL,
      'species=' || :NEW.species_id || ', category=' || :NEW.category_code || ', active=' || :NEW.is_active);
  ELSIF UPDATING THEN
    pkg_audit.log_change('PROTECTED_SPECIES', :NEW.protected_id, 'UPDATE',
      'category=' || :OLD.category_code || ', active=' || :OLD.is_active,
      'category=' || :NEW.category_code || ', active=' || :NEW.is_active);
  ELSE
    pkg_audit.log_change('PROTECTED_SPECIES', :OLD.protected_id, 'DELETE',
      'species=' || :OLD.species_id || ', category=' || :OLD.category_code, NULL);
  END IF;
END trg_audit_protected;
/

SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;   
SELECT trigger_name, status FROM user_triggers ORDER BY 1;                      