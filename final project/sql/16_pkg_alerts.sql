-- 16_pkg_alerts.sql | Every action checks role and account in PL/SQL.
CREATE OR REPLACE PACKAGE pkg_alerts AS
  PROCEDURE backfill_alerts(p_username IN VARCHAR2);
  PROCEDURE show_open_alerts(p_username IN VARCHAR2, p_limit IN PLS_INTEGER DEFAULT 20);
  PROCEDURE confirm_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE dismiss_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE add_followup(p_username IN VARCHAR2, p_alert_id IN NUMBER, p_text IN VARCHAR2);
  PROCEDURE show_my_notifications(p_username IN VARCHAR2, p_limit IN PLS_INTEGER DEFAULT 10);
END pkg_alerts;
/
CREATE OR REPLACE PACKAGE BODY pkg_alerts AS

  -- user_id_of (private): looks up the user id. Only called in PL/SQL assignments,
  -- never inside a SQL statement.
  FUNCTION user_id_of(p_username IN VARCHAR2) RETURN NUMBER IS
    l_id app_users.user_id%TYPE;
  BEGIN
    SELECT user_id INTO l_id FROM app_users WHERE username = UPPER(TRIM(p_username));
    RETURN l_id;
  END user_id_of;

  -- backfill_alerts: Data Admin only. One-off: creates alerts for sightings that existed
  -- before the trigger (active protected animals with no alert yet). Triggers do the rest.
  PROCEDURE backfill_alerts(p_username IN VARCHAR2) IS
    l_n NUMBER;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_admin);
    INSERT INTO alerts (sighting_id, protected_id, area_id)
    SELECT s.sighting_id, p.protected_id, s.area_id
      FROM sightings s
      JOIN protected_species p ON p.species_id = s.species_id AND p.is_active = 'Y'
     WHERE NOT EXISTS (SELECT 1 FROM alerts a WHERE a.sighting_id = s.sighting_id);
    l_n := SQL%ROWCOUNT;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('alerts created: ' || l_n);
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END backfill_alerts;

  -- show_open_alerts: Ranger/Officer or Data Admin. Prints unresolved alerts, newest sighting first.
  PROCEDURE show_open_alerts(p_username IN VARCHAR2, p_limit IN PLS_INTEGER DEFAULT 20) IS
    l_total NUMBER;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_ranger, pkg_security.c_admin);
    SELECT COUNT(*) INTO l_total FROM alerts WHERE alert_status = 'OPEN';
    DBMS_OUTPUT.PUT_LINE('Open alerts: ' || l_total || ' (showing up to ' || p_limit || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('ALERT',8) || RPAD('SPECIES',32) || RPAD('CAT',5)
                         || RPAD('DATE',12) || 'PROVINCE');
    FOR r IN (SELECT a.alert_id, sp.scientific_name, p.category_code, s.event_date,
                     NVL(ar.province, 'n/a') province
                FROM alerts a
                JOIN protected_species p ON p.protected_id = a.protected_id
                JOIN species sp ON sp.species_id = p.species_id
                JOIN sightings s ON s.sighting_id = a.sighting_id
                LEFT JOIN areas ar ON ar.area_id = a.area_id
               WHERE a.alert_status = 'OPEN'
               ORDER BY s.event_date DESC, a.alert_id
               FETCH FIRST p_limit ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.alert_id,8) || RPAD(SUBSTR(r.scientific_name,1,30),32)
        || RPAD(r.category_code,5) || RPAD(TO_CHAR(r.event_date,'YYYY-MM-DD'),12) || r.province);
    END LOOP;
  END show_open_alerts;

  -- resolve_alert (private): marks an OPEN alert CONFIRMED or DISMISSED. Ranger/Officer only (rule 6).
  PROCEDURE resolve_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER,
                          p_status IN VARCHAR2, p_note IN VARCHAR2) IS
    l_uid    NUMBER;
    l_status alerts.alert_status%TYPE;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_ranger);
    l_uid := user_id_of(p_username);
    UPDATE alerts
       SET alert_status = p_status, resolved_by = l_uid, resolved_at = SYSTIMESTAMP
     WHERE alert_id = p_alert_id AND alert_status = 'OPEN';
    IF SQL%ROWCOUNT = 0 THEN
      BEGIN
        SELECT alert_status INTO l_status FROM alerts WHERE alert_id = p_alert_id;
        RAISE_APPLICATION_ERROR(-20151, 'Alert ' || p_alert_id || ' is already ' || l_status);
      EXCEPTION WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20150, 'Alert ' || p_alert_id || ' does not exist');
      END;
    END IF;
    INSERT INTO alert_actions (alert_id, action_by, action_text)
    VALUES (p_alert_id, l_uid, p_status || ': ' || NVL(p_note, 'no note'));
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' ' || p_status || ' by ' || UPPER(TRIM(p_username)));
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END resolve_alert;

  PROCEDURE confirm_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN resolve_alert(p_username, p_alert_id, 'CONFIRMED', p_note); END confirm_alert;

  PROCEDURE dismiss_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN resolve_alert(p_username, p_alert_id, 'DISMISSED', p_note); END dismiss_alert;

  -- add_followup: Ranger/Officer only. Records a follow-up action on an existing alert.
  PROCEDURE add_followup(p_username IN VARCHAR2, p_alert_id IN NUMBER, p_text IN VARCHAR2) IS
    l_n   NUMBER;
    l_uid NUMBER;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_ranger);
    IF TRIM(p_text) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20152, 'Follow-up text cannot be empty');
    END IF;
    SELECT COUNT(*) INTO l_n FROM alerts WHERE alert_id = p_alert_id;
    IF l_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20150, 'Alert ' || p_alert_id || ' does not exist');
    END IF;
    l_uid := user_id_of(p_username);
    INSERT INTO alert_actions (alert_id, action_by, action_text)
    VALUES (p_alert_id, l_uid, 'FOLLOW-UP: ' || SUBSTR(p_text, 1, 980));
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Follow-up saved for alert ' || p_alert_id);
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END add_followup;

  -- show_my_notifications: any ACTIVE user sees their own latest notifications.
  PROCEDURE show_my_notifications(p_username IN VARCHAR2, p_limit IN PLS_INTEGER DEFAULT 10) IS
    l_role   roles.role_name%TYPE;
    l_uid    NUMBER;
    l_unread NUMBER;
  BEGIN
    l_role := pkg_security.get_role(p_username);   -- blocks unknown and inactive users
    l_uid  := user_id_of(p_username);
    SELECT COUNT(*) INTO l_unread FROM notifications
     WHERE user_id = l_uid AND is_read = 'N';
    DBMS_OUTPUT.PUT_LINE('Unread notifications: ' || l_unread);
    FOR r IN (SELECT message, created_at FROM notifications
               WHERE user_id = l_uid
               ORDER BY notification_id DESC FETCH FIRST p_limit ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(TO_CHAR(r.created_at,'YYYY-MM-DD HH24:MI') || '  ' || r.message);
    END LOOP;
  END show_my_notifications;

END pkg_alerts;
/
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;   -- must be no rows