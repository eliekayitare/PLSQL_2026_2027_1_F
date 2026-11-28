/* =====================================================================
   File    : 11_security_pkg.sql         Run as: LFS_OWNER
   Purpose : SEC_PKG - the security check used by EVERY action.
             authorize(user, action) checks, in this order:
               1. the user exists ............ else ORA-20001
               2. the user is active ......... else ORA-20002   (proposal BR1)
               3. the role allows the action . else ORA-20003   (proposal BR1)
             A refused attempt is written to AUDIT_LOG (even though the
             action itself is cancelled) - see log_event.
             login(user, password) checks the password hash and locks the
             account after MAX_FAILED_LOGINS failed attempts.
   ===================================================================== */

CREATE OR REPLACE PACKAGE sec_pkg AS

  -- custom exceptions (named errors) used by all packages
  e_unknown_user    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_user,   -20001);
  e_inactive_user   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive_user,  -20002);
  e_not_authorised  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_authorised, -20003);
  e_wrong_password  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_wrong_password, -20004);

  -- the application user doing the current action (read by the audit triggers)
  FUNCTION  current_app_user RETURN VARCHAR2;

  -- stop with an error unless p_username may perform p_action
  PROCEDURE authorize (p_username IN VARCHAR2, p_action IN VARCHAR2);

  -- TRUE if the user is active and the role has the action (no error, no log)
  FUNCTION  can (p_username IN VARCHAR2, p_action IN VARCHAR2) RETURN BOOLEAN;

  -- user_id of a username (error ORA-20001 if unknown)
  FUNCTION  user_id_of (p_username IN VARCHAR2) RETURN NUMBER;

  -- check the password; returns the role code (ADMIN / ANALYST / OFFICER)
  FUNCTION  login (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2;

  -- write one history line, even if the caller later rolls back
  PROCEDURE log_event (p_event IN VARCHAR2, p_table IN VARCHAR2 DEFAULT NULL,
                       p_key   IN VARCHAR2 DEFAULT NULL, p_details IN VARCHAR2 DEFAULT NULL);
END sec_pkg;
/

CREATE OR REPLACE PACKAGE BODY sec_pkg AS

  g_user VARCHAR2(30);   -- set by authorize / login

  FUNCTION current_app_user RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(g_user, LOWER(USER));   -- direct SQL Developer work shows the DB user
  END current_app_user;

  PROCEDURE log_event (p_event IN VARCHAR2, p_table IN VARCHAR2 DEFAULT NULL,
                       p_key   IN VARCHAR2 DEFAULT NULL, p_details IN VARCHAR2 DEFAULT NULL) IS
    PRAGMA AUTONOMOUS_TRANSACTION;     -- saved on its own, not undone by the caller's rollback
  BEGIN
    INSERT INTO audit_log (app_username, event_type, table_name, record_key, details)
    VALUES (current_app_user, p_event, p_table, p_key, SUBSTR(p_details, 1, 1000));
    COMMIT;
  END log_event;

  PROCEDURE authorize (p_username IN VARCHAR2, p_action IN VARCHAR2) IS
    v_user  app_user%ROWTYPE;
    v_count PLS_INTEGER;
  BEGIN
    g_user := LOWER(p_username);

    BEGIN
      SELECT * INTO v_user FROM app_user WHERE username = LOWER(p_username);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        log_event('ACCESS_DENIED', NULL, p_action, 'Unknown user ' || p_username);
        RAISE_APPLICATION_ERROR(-20001, 'User "' || p_username || '" does not exist.');
    END;

    IF v_user.is_active = 'N' THEN
      log_event('ACCESS_DENIED', NULL, p_action, 'Inactive account');
      RAISE_APPLICATION_ERROR(-20002,
        'Account "' || v_user.username || '" is inactive. Ask the administrator to activate it.');
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM   role_permission
    WHERE  role_code = v_user.role_code AND action_code = p_action;

    IF v_count = 0 THEN
      log_event('ACCESS_DENIED', NULL, p_action, 'Role ' || v_user.role_code || ' lacks ' || p_action);
      RAISE_APPLICATION_ERROR(-20003,
        'Role ' || v_user.role_code || ' is not allowed to do ' || p_action || '.');
    END IF;
  END authorize;

  FUNCTION can (p_username IN VARCHAR2, p_action IN VARCHAR2) RETURN BOOLEAN IS
    v_count PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO v_count
    FROM   app_user u JOIN role_permission p ON p.role_code = u.role_code
    WHERE  u.username = LOWER(p_username) AND u.is_active = 'Y' AND p.action_code = p_action;
    RETURN v_count > 0;
  END can;

  FUNCTION user_id_of (p_username IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    SELECT user_id INTO v_id FROM app_user WHERE username = LOWER(p_username);
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'User "' || p_username || '" does not exist.');
  END user_id_of;

  FUNCTION login (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2 IS
    v_user app_user%ROWTYPE;
    v_hash RAW(32);
  BEGIN
    g_user := LOWER(p_username);
    BEGIN
      SELECT * INTO v_user FROM app_user WHERE username = LOWER(p_username);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        log_event('LOGIN_FAILED', 'APP_USER', p_username, 'Unknown user');
        RAISE_APPLICATION_ERROR(-20004, 'Wrong username or password.');
    END;

    IF v_user.is_active = 'N' THEN
      log_event('LOGIN_FAILED', 'APP_USER', v_user.username, 'Inactive account');
      RAISE_APPLICATION_ERROR(-20002,
        'Account "' || v_user.username || '" is inactive. Ask the administrator to activate it.');
    END IF;

    -- STANDARD_HASH is a SQL function, so it is called through a SELECT
    SELECT STANDARD_HASH(v_user.username || ':' || p_password, 'SHA256') INTO v_hash FROM dual;

    IF v_hash <> v_user.password_hash THEN
      -- count the failure; lock the account when the limit is reached
      UPDATE app_user
      SET    failed_logins = failed_logins + 1,
             is_active = CASE WHEN failed_logins + 1 >= util_pkg.get_param('MAX_FAILED_LOGINS')
                              THEN 'N' ELSE is_active END
      WHERE  user_id = v_user.user_id;
      COMMIT;
      log_event('LOGIN_FAILED', 'APP_USER', v_user.username,
                'Wrong password (attempt ' || (v_user.failed_logins + 1) || ')');
      RAISE_APPLICATION_ERROR(-20004, 'Wrong username or password.');
    END IF;

    UPDATE app_user SET failed_logins = 0, last_login_at = SYSTIMESTAMP
    WHERE  user_id = v_user.user_id;
    COMMIT;
    log_event('LOGIN', 'APP_USER', v_user.username, 'Role ' || v_user.role_code);
    RETURN v_user.role_code;
  END login;

END sec_pkg;
/

SHOW ERRORS PACKAGE BODY sec_pkg
