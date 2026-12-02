-- ---------------------------------------------------------------------
-- 0. One-time change: AUDIT_HISTORY.action may now also be
--    LOGIN, LOGOUT or DENIED (security events). Safe to re-run.
-- ---------------------------------------------------------------------
BEGIN
  FOR c IN (SELECT constraint_name
            FROM   user_constraints
            WHERE  table_name = 'AUDIT_HISTORY'
            AND    constraint_type = 'C'
            AND    UPPER(search_condition_vc) LIKE '%ACTION IN%')
  LOOP
    EXECUTE IMMEDIATE 'ALTER TABLE audit_history DROP CONSTRAINT ' || c.constraint_name;
  END LOOP;
  EXECUTE IMMEDIATE q'[ALTER TABLE audit_history ADD CHECK
    (action IN ('INSERT','UPDATE','DELETE','LOGIN','LOGOUT','DENIED'))]';
END;
/

-- ---------------------------------------------------------------------
-- 1. Package specification: what other code (and the website) can call
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_security AS

  -- SHA-256 of 'username:password', as stored in APP_USER.password_hash
  FUNCTION hash_password (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2;

  -- Authentication
  PROCEDURE login  (p_username IN VARCHAR2, p_password IN VARCHAR2);
  PROCEDURE logout;
  -- The website keeps the user_id in its own server session and calls
  -- this at the start of every request (the user is checked again).
  PROCEDURE set_user (p_user_id IN NUMBER);

  -- Who is logged in now (NULL when nobody)
  FUNCTION is_logged_in RETURN BOOLEAN;
  FUNCTION get_user_id  RETURN NUMBER;
  FUNCTION get_username RETURN VARCHAR2;
  FUNCTION get_role     RETURN VARCHAR2;   -- main role, e.g. 'SUPERVISOR'
  FUNCTION get_district RETURN NUMBER;     -- only for DATA_ENTRY users
  FUNCTION has_role (p_role IN VARCHAR2) RETURN BOOLEAN;

  -- Authorization checks: raise a clear error when not allowed
  PROCEDURE require_login;
  -- p_roles: allowed roles, comma separated, e.g. 'ADMIN,DATA_ENTRY'
  PROCEDURE require_role     (p_roles IN VARCHAR2, p_action IN VARCHAR2);
  -- DATA_ENTRY users may only touch their own district; other roles pass
  PROCEDURE require_district (p_district_id IN NUMBER, p_action IN VARCHAR2);

  -- User management (ADMIN only)
  PROCEDURE create_user (p_username  IN VARCHAR2, p_full_name IN VARCHAR2,
                         p_password  IN VARCHAR2, p_role      IN VARCHAR2,
                         p_district_id IN NUMBER DEFAULT NULL);
  PROCEDURE set_active  (p_username IN VARCHAR2, p_active IN CHAR);   -- 'Y' or 'N'
  PROCEDURE change_password (p_username IN VARCHAR2, p_new_password IN VARCHAR2);

  -- Write one security event to AUDIT_HISTORY (kept even after a rollback)
  PROCEDURE log_event (p_user_id IN NUMBER, p_role IN VARCHAR2, p_action IN VARCHAR2,
                       p_key IN VARCHAR2, p_reason IN VARCHAR2);

END pkg_security;
/

-- ---------------------------------------------------------------------
-- 2. Package body
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_security AS

  -- the logged-in user, kept for this database session
  g_user_id   app_user.user_id%TYPE;
  g_username  app_user.username%TYPE;
  g_role      app_role.role_name%TYPE;
  g_roles     VARCHAR2(200);            -- all roles, e.g. ',ADMIN,'
  g_district  app_user.district_id%TYPE;

  -- ------------------------------------------------------------------
  PROCEDURE log_event (p_user_id IN NUMBER, p_role IN VARCHAR2, p_action IN VARCHAR2,
                       p_key IN VARCHAR2, p_reason IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;      -- saved on its own, even if the caller rolls back
  BEGIN
    INSERT INTO audit_history (user_id, role_name, table_name, record_key, action, reason)
    VALUES (p_user_id, p_role, 'APP_USER', SUBSTR(p_key, 1, 100), p_action, SUBSTR(p_reason, 1, 400));
    COMMIT;
  END log_event;

  -- ------------------------------------------------------------------
  FUNCTION hash_password (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2 IS
    v_hash VARCHAR2(128);
  BEGIN
    SELECT RAWTOHEX(STANDARD_HASH(LOWER(TRIM(p_username)) || ':' || p_password, 'SHA256'))
    INTO   v_hash
    FROM   dual;
    RETURN v_hash;
  END hash_password;

  -- ------------------------------------------------------------------
  -- loads the user's roles and district into the session variables
  PROCEDURE load_session (p_user_id IN NUMBER) IS
  BEGIN
    SELECT u.user_id, u.username, u.district_id
    INTO   g_user_id, g_username, g_district
    FROM   app_user u
    WHERE  u.user_id = p_user_id;

    g_roles := ',';
    g_role  := NULL;
    FOR r IN (SELECT ar.role_name
              FROM   user_role ur
              JOIN   app_role  ar ON ar.role_id = ur.role_id
              WHERE  ur.user_id = p_user_id
              ORDER  BY ar.role_id)               -- lowest id = main role
    LOOP
      g_roles := g_roles || r.role_name || ',';
      IF g_role IS NULL THEN g_role := r.role_name; END IF;
    END LOOP;

    DBMS_SESSION.SET_IDENTIFIER(g_username);       -- visible to the DBA in V$SESSION
  END load_session;

  PROCEDURE clear_session IS
  BEGIN
    g_user_id := NULL;  g_username := NULL;  g_role := NULL;
    g_roles   := NULL;  g_district := NULL;
    DBMS_SESSION.CLEAR_IDENTIFIER;
  END clear_session;

  -- ------------------------------------------------------------------
  PROCEDURE login (p_username IN VARCHAR2, p_password IN VARCHAR2) IS
    v_user app_user%ROWTYPE;
    v_role app_role.role_name%TYPE;
  BEGIN
    clear_session;

    BEGIN
      SELECT * INTO v_user FROM app_user WHERE username = LOWER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        -- same message as a wrong password: do not tell which part was wrong
        pkg_errors.raise_error(pkg_errors.c_wrong_login);
    END;

    SELECT MIN(ar.role_name) KEEP (DENSE_RANK FIRST ORDER BY ar.role_id)
    INTO   v_role
    FROM   user_role ur JOIN app_role ar ON ar.role_id = ur.role_id
    WHERE  ur.user_id = v_user.user_id;

    IF v_user.password_hash <> hash_password(p_username, p_password) THEN
      log_event(v_user.user_id, v_role, 'DENIED', v_user.username, 'Login refused: wrong password');
      pkg_errors.raise_error(pkg_errors.c_wrong_login);
    END IF;

    IF v_user.is_active = 'N' THEN
      log_event(v_user.user_id, v_role, 'DENIED', v_user.username, 'Login refused: account deactivated');
      pkg_errors.raise_error(pkg_errors.c_inactive_user, v_user.username);
    END IF;

    load_session(v_user.user_id);
    log_event(g_user_id, g_role, 'LOGIN', g_username, 'Logged in');
  END login;

  -- ------------------------------------------------------------------
  PROCEDURE logout IS
  BEGIN
    IF g_user_id IS NOT NULL THEN
      log_event(g_user_id, g_role, 'LOGOUT', g_username, 'Logged out');
    END IF;
    clear_session;
  END logout;

  -- ------------------------------------------------------------------
  PROCEDURE set_user (p_user_id IN NUMBER) IS
    v_active app_user.is_active%TYPE;
  BEGIN
    clear_session;
    BEGIN
      SELECT is_active INTO v_active FROM app_user WHERE user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_errors.raise_error(pkg_errors.c_not_logged_in, 'unknown user ' || p_user_id);
    END;
    IF v_active = 'N' THEN                       -- deactivated while logged in
      pkg_errors.raise_error(pkg_errors.c_inactive_user);
    END IF;
    load_session(p_user_id);
  END set_user;

  -- ------------------------------------------------------------------
  FUNCTION is_logged_in RETURN BOOLEAN IS BEGIN RETURN g_user_id IS NOT NULL; END;
  FUNCTION get_user_id  RETURN NUMBER   IS BEGIN RETURN g_user_id;  END;
  FUNCTION get_username RETURN VARCHAR2 IS BEGIN RETURN g_username; END;
  FUNCTION get_role     RETURN VARCHAR2 IS BEGIN RETURN g_role;     END;
  FUNCTION get_district RETURN NUMBER   IS BEGIN RETURN g_district; END;

  FUNCTION has_role (p_role IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    RETURN INSTR(g_roles, ',' || UPPER(TRIM(p_role)) || ',') > 0;
  END has_role;

  -- ------------------------------------------------------------------
  PROCEDURE require_login IS
    v_active app_user.is_active%TYPE;
  BEGIN
    IF g_user_id IS NULL THEN
      pkg_errors.raise_error(pkg_errors.c_not_logged_in);
    END IF;
    -- an admin may have deactivated this user after the login
    SELECT is_active INTO v_active FROM app_user WHERE user_id = g_user_id;
    IF v_active = 'N' THEN
      clear_session;
      pkg_errors.raise_error(pkg_errors.c_inactive_user);
    END IF;
  END require_login;

  -- ------------------------------------------------------------------
  PROCEDURE require_role (p_roles IN VARCHAR2, p_action IN VARCHAR2) IS
    v_list VARCHAR2(200) := ',' || REPLACE(UPPER(p_roles), ' ', '') || ',';
    v_ok   BOOLEAN := FALSE;
    v_pos  PLS_INTEGER := 2;
    v_next PLS_INTEGER;
  BEGIN
    require_login;
    -- walk through the allowed roles: does the user hold one of them?
    LOOP
      v_next := INSTR(v_list, ',', v_pos);
      EXIT WHEN v_next = 0;
      IF v_next > v_pos AND has_role(SUBSTR(v_list, v_pos, v_next - v_pos)) THEN
        v_ok := TRUE;
        EXIT;
      END IF;
      v_pos := v_next + 1;
    END LOOP;

    IF NOT v_ok THEN
      log_event(g_user_id, g_role, 'DENIED', g_username,
                'Refused: ' || g_role || ' tried to ' || p_action);
      pkg_errors.raise_error(pkg_errors.c_no_permission,
                             g_role || ' cannot ' || p_action || ' (allowed: ' || p_roles || ')');
    END IF;
  END require_role;

  -- ------------------------------------------------------------------
  PROCEDURE require_district (p_district_id IN NUMBER, p_action IN VARCHAR2) IS
    v_name district.district_name%TYPE;
  BEGIN
    require_login;
    IF has_role('DATA_ENTRY') AND NOT has_role('ADMIN')
       AND (g_district IS NULL OR g_district <> p_district_id) THEN
      SELECT MAX(district_name) INTO v_name FROM district WHERE district_id = p_district_id;
      log_event(g_user_id, g_role, 'DENIED', g_username,
                'Refused: tried to ' || p_action || ' in ' || NVL(v_name, TO_CHAR(p_district_id)));
      pkg_errors.raise_error(pkg_errors.c_wrong_district,
                             g_username || ' tried to ' || p_action || ' in ' || NVL(v_name, TO_CHAR(p_district_id)));
    END IF;
  END require_district;

  -- ------------------------------------------------------------------
  PROCEDURE create_user (p_username  IN VARCHAR2, p_full_name IN VARCHAR2,
                         p_password  IN VARCHAR2, p_role      IN VARCHAR2,
                         p_district_id IN NUMBER DEFAULT NULL) IS
    v_user_id app_user.user_id%TYPE;
    v_role_id app_role.role_id%TYPE;
  BEGIN
    require_role('ADMIN', 'create users');

    IF p_password IS NULL OR LENGTH(p_password) < 8 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the password needs at least 8 characters');
    END IF;

    BEGIN
      SELECT role_id INTO v_role_id FROM app_role WHERE role_name = UPPER(TRIM(p_role));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_errors.raise_error(pkg_errors.c_not_found, 'role ' || p_role);
    END;

    IF UPPER(TRIM(p_role)) = 'DATA_ENTRY' AND p_district_id IS NULL THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'a DATA_ENTRY user needs a district');
    END IF;

    BEGIN
      INSERT INTO app_user (username, full_name, password_hash, district_id)
      VALUES (LOWER(TRIM(p_username)), p_full_name,
              hash_password(p_username, p_password), p_district_id)
      RETURNING user_id INTO v_user_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        pkg_errors.raise_error(pkg_errors.c_duplicate, 'username ' || p_username);
    END;

    INSERT INTO user_role (user_id, role_id) VALUES (v_user_id, v_role_id);
    COMMIT;
    log_event(g_user_id, g_role, 'INSERT', LOWER(TRIM(p_username)),
              'User created with role ' || UPPER(TRIM(p_role)));
  END create_user;

  -- ------------------------------------------------------------------
  PROCEDURE set_active (p_username IN VARCHAR2, p_active IN CHAR) IS
  BEGIN
    require_role('ADMIN', 'activate or deactivate users');

    IF p_active NOT IN ('Y', 'N') THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'active must be Y or N');
    END IF;
    IF LOWER(TRIM(p_username)) = g_username AND p_active = 'N' THEN
      pkg_errors.raise_error(pkg_errors.c_rule_broken, 'you cannot deactivate yourself');
    END IF;

    UPDATE app_user SET is_active = p_active WHERE username = LOWER(TRIM(p_username));
    IF SQL%ROWCOUNT = 0 THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'user ' || p_username);
    END IF;
    COMMIT;
    log_event(g_user_id, g_role, 'UPDATE', LOWER(TRIM(p_username)),
              CASE p_active WHEN 'Y' THEN 'User activated' ELSE 'User deactivated' END);
  END set_active;

  -- ------------------------------------------------------------------
  -- ADMIN may change anybody's password; other users only their own
  PROCEDURE change_password (p_username IN VARCHAR2, p_new_password IN VARCHAR2) IS
  BEGIN
    require_login;
    IF LOWER(TRIM(p_username)) <> g_username THEN
      require_role('ADMIN', 'change another user''s password');
    END IF;
    IF p_new_password IS NULL OR LENGTH(p_new_password) < 8 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the password needs at least 8 characters');
    END IF;

    UPDATE app_user
    SET    password_hash = hash_password(p_username, p_new_password)
    WHERE  username = LOWER(TRIM(p_username));
    IF SQL%ROWCOUNT = 0 THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'user ' || p_username);
    END IF;
    COMMIT;
    log_event(g_user_id, g_role, 'UPDATE', LOWER(TRIM(p_username)), 'Password changed');
  END change_password;

END pkg_security;
/

SHOW ERRORS PACKAGE BODY pkg_security

-- ---------------------------------------------------------------------
-- 3. Quick test (the full tests come in 14_test_security.sql)
--    expected:
--      Logged in: patrick, role ADMIN, district -
--      Logged out
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  pkg_security.login('patrick', 'Admin#2026');
  DBMS_OUTPUT.PUT_LINE('Logged in: ' || pkg_security.get_username ||
                       ', role ' || pkg_security.get_role ||
                       ', district ' || NVL(TO_CHAR(pkg_security.get_district), '-'));
  pkg_security.logout;
  DBMS_OUTPUT.PUT_LINE('Logged out');
END;
/

-- the two events just written to the history
SELECT audit_id, user_id, role_name, action, record_key, reason,
       TO_CHAR(changed_at, 'YYYY-MM-DD HH24:MI:SS') AS changed_at
FROM   audit_history
ORDER  BY audit_id DESC
FETCH  FIRST 5 ROWS ONLY;