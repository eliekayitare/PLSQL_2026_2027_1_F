-- Run as MINDBRIDGE.
-- mb_core: who is logged in, what role they have, custom errors, and the audit history.

CREATE OR REPLACE PACKAGE mb_core AS
  -- Error numbers used across the whole system (-20001 .. -20099).
  c_err_not_logged_in  CONSTANT PLS_INTEGER := -20001;
  c_err_inactive       CONSTANT PLS_INTEGER := -20002;
  c_err_access_denied  CONSTANT PLS_INTEGER := -20003;
  c_err_rule           CONSTANT PLS_INTEGER := -20004;
  c_err_not_found      CONSTANT PLS_INTEGER := -20005;
  c_err_bad_input      CONSTANT PLS_INTEGER := -20006;
  c_err_login          CONSTANT PLS_INTEGER := -20007;

  e_not_logged_in  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_logged_in, -20001);
  e_inactive       EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive,      -20002);
  e_access_denied  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_access_denied, -20003);
  e_rule_broken    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule_broken,   -20004);
  e_not_found      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_found,     -20005);
  e_bad_input      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_bad_input,     -20006);
  e_login_failed   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_login_failed,  -20007);

  FUNCTION  hash_password(p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2;
  PROCEDURE login(p_username IN VARCHAR2, p_password IN VARCHAR2);
  PROCEDURE logout;

  FUNCTION  current_username RETURN VARCHAR2;
  FUNCTION  current_user_id  RETURN NUMBER;
  FUNCTION  current_role     RETURN VARCHAR2;
  FUNCTION  actor            RETURN VARCHAR2;

  -- p_roles is a comma list, e.g. 'ADMIN,THERAPIST'. Raises an error if the caller may not act.
  PROCEDURE require_role(p_roles IN VARCHAR2);

  FUNCTION  current_patient_id   RETURN NUMBER;
  FUNCTION  current_therapist_id RETURN NUMBER;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_message IN VARCHAR2);

  PROCEDURE log_audit(p_table     IN VARCHAR2,
                      p_record_id IN VARCHAR2,
                      p_action    IN VARCHAR2,
                      p_old       IN VARCHAR2 DEFAULT NULL,
                      p_new       IN VARCHAR2 DEFAULT NULL);

  -- Records a refused or failed action. Runs in its own transaction, so the record survives
  -- the ROLLBACK of the action that failed.
  PROCEDURE log_failure(p_action IN VARCHAR2, p_message IN VARCHAR2);
END mb_core;
/

CREATE OR REPLACE PACKAGE BODY mb_core AS
  g_user_id   app_users.user_id%TYPE;
  g_username  app_users.username%TYPE;
  g_role      app_users.role_code%TYPE;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_message IN VARCHAR2) IS
  BEGIN
    RAISE_APPLICATION_ERROR(p_code, p_message);
  END raise_error;

  FUNCTION hash_password(p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2 IS
    l_hash VARCHAR2(64);
  BEGIN
    -- The username acts as a salt, so two people with the same password get different hashes.
    SELECT RAWTOHEX(STANDARD_HASH(LOWER(p_username) || ':' || p_password, 'SHA256'))
      INTO l_hash
      FROM dual;
    RETURN l_hash;
  END hash_password;

  PROCEDURE login(p_username IN VARCHAR2, p_password IN VARCHAR2) IS
    l_user app_users%ROWTYPE;
  BEGIN
    BEGIN
      SELECT * INTO l_user FROM app_users WHERE username = LOWER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_error(c_err_login, 'Login failed: wrong username or password.');
    END;

    IF l_user.password_hash <> hash_password(l_user.username, p_password) THEN
      raise_error(c_err_login, 'Login failed: wrong username or password.');
    END IF;

    IF l_user.status <> 'ACTIVE' THEN
      raise_error(c_err_inactive, 'Account "' || l_user.username || '" is inactive. Contact an administrator.');
    END IF;

    g_user_id  := l_user.user_id;
    g_username := l_user.username;
    g_role     := l_user.role_code;

    UPDATE app_users SET last_login = SYSDATE WHERE user_id = g_user_id;
    log_audit('APP_USERS', g_user_id, 'LOGIN', NULL, 'role=' || g_role);
  END login;

  PROCEDURE logout IS
  BEGIN
    IF g_username IS NOT NULL THEN
      log_audit('APP_USERS', g_user_id, 'LOGOUT');
    END IF;
    g_user_id := NULL;  g_username := NULL;  g_role := NULL;
  END logout;

  FUNCTION current_username RETURN VARCHAR2 IS BEGIN RETURN g_username; END;
  FUNCTION current_user_id  RETURN NUMBER   IS BEGIN RETURN g_user_id;  END;
  FUNCTION current_role     RETURN VARCHAR2 IS BEGIN RETURN g_role;     END;

  FUNCTION actor RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(g_username, 'db:' || SYS_CONTEXT('USERENV', 'SESSION_USER'));
  END actor;

  PROCEDURE require_role(p_roles IN VARCHAR2) IS
    l_status app_users.status%TYPE;
    l_role   app_users.role_code%TYPE;
  BEGIN
    IF g_user_id IS NULL THEN
      raise_error(c_err_not_logged_in, 'You are not logged in. Run mb_app.login(''username'', ''password'') first.');
    END IF;

    -- Re-read the account every time: if an admin deactivates someone, it applies immediately,
    -- not only at their next login.
    SELECT status, role_code INTO l_status, l_role FROM app_users WHERE user_id = g_user_id;

    IF l_status <> 'ACTIVE' THEN
      raise_error(c_err_inactive, 'Account "' || g_username || '" is inactive. No action is allowed.');
    END IF;

    g_role := l_role;

    IF INSTR(',' || UPPER(REPLACE(p_roles, ' ')) || ',', ',' || l_role || ',') = 0 THEN
      raise_error(c_err_access_denied,
        'Access denied: role ' || l_role || ' cannot do this action. Allowed role(s): ' || p_roles || '.');
    END IF;
  END require_role;

  FUNCTION current_patient_id RETURN NUMBER IS
    l_id patients.patient_id%TYPE;
  BEGIN
    SELECT patient_id INTO l_id FROM patients WHERE user_id = g_user_id;
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      raise_error(c_err_not_found, 'No patient profile is linked to user "' || g_username || '".');
  END current_patient_id;

  FUNCTION current_therapist_id RETURN NUMBER IS
    l_id therapists.therapist_id%TYPE;
  BEGIN
    SELECT therapist_id INTO l_id FROM therapists WHERE user_id = g_user_id;
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      raise_error(c_err_not_found, 'No therapist profile is linked to user "' || g_username || '".');
  END current_therapist_id;

  PROCEDURE log_audit(p_table     IN VARCHAR2,
                      p_record_id IN VARCHAR2,
                      p_action    IN VARCHAR2,
                      p_old       IN VARCHAR2 DEFAULT NULL,
                      p_new       IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, done_by)
    VALUES (p_table, p_record_id, p_action, SUBSTR(p_old, 1, 1000), SUBSTR(p_new, 1, 1000), actor);
  END log_audit;

  PROCEDURE log_failure(p_action IN VARCHAR2, p_message IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, done_by)
    VALUES ('MB_APP', SUBSTR(p_action, 1, 40), 'REFUSED', NULL, SUBSTR(p_message, 1, 1000), actor);
    COMMIT;
  END log_failure;
END mb_core;
/
