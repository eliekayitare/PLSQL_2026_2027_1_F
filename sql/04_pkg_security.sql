-- =====================================================================
-- Food Safe Watch - 04_pkg_security.sql
-- Run as FOODSAFE (XEPDB1).
--
-- SECURITY: one package that every action calls FIRST.
--   login         - "log in" as an application user (public1, inspector1 ...)
--   require_role  - stops the action unless the logged-in user is ACTIVE
--                   (rule 1) and has an allowed ROLE (rule 2)
--   current_...   - who is logged in; the history (step 5) uses this to save
--                   the APPLICATION user, not the database user FOODSAFE
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- =====================================================================
-- 1. SPECIFICATION - what other code can call
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_security AS

  -- ===== My own error =====
  -- e_access_denied = this user may not do this action   (error -20001)
  e_access_denied  EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_access_denied, -20001);

  -- ===== Log in / log out =====
  -- Example:  pkg_security.login('inspector1');
  PROCEDURE login (p_username IN VARCHAR2);
  PROCEDURE logout;

  -- ===== The access check, called first by every action =====
  -- p_roles  = roles allowed, separated by commas, e.g. 'INSPECTOR,ADMIN'
  -- p_action = what the user tried to do (used in the error message)
  -- Example:  pkg_security.require_role('INSPECTOR,ADMIN', 'close an alert');
  PROCEDURE require_role (p_roles IN VARCHAR2, p_action IN VARCHAR2);

  -- ===== Who is logged in =====
  FUNCTION current_username RETURN VARCHAR2;   -- e.g. 'inspector1'
  FUNCTION current_user_id  RETURN NUMBER;     -- e.g. 2
  FUNCTION current_role     RETURN VARCHAR2;   -- e.g. 'INSPECTOR'

END pkg_security;
/

-- =====================================================================
-- 2. BODY - how it works
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_security AS

  -- The logged-in user is kept in these package variables.
  -- They live as long as the session (the SQL Developer connection).
  g_user_id   app_users.user_id%TYPE;
  g_username  app_users.username%TYPE;
  g_role      roles.role_name%TYPE;

  -- ---------------------------------------------------------------
  -- logout: forget the logged-in user
  -- ---------------------------------------------------------------
  PROCEDURE logout IS
  BEGIN
    g_user_id  := NULL;
    g_username := NULL;
    g_role     := NULL;
  END logout;

  -- ---------------------------------------------------------------
  -- login: find the user, refuse inactive accounts (rule 1)
  -- ---------------------------------------------------------------
  PROCEDURE login (p_username IN VARCHAR2) IS
    v_id      app_users.user_id%TYPE;
    v_name    app_users.username%TYPE;
    v_active  app_users.is_active%TYPE;
    v_role    roles.role_name%TYPE;
  BEGIN
    logout;   -- start clean: a failed login leaves nobody logged in

    SELECT u.user_id, u.username, u.is_active, r.role_name
    INTO   v_id, v_name, v_active, v_role
    FROM   app_users u
    JOIN   roles r ON r.role_id = u.role_id
    WHERE  u.username = LOWER(TRIM(p_username));

    IF v_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Rule 1: account "' || v_name || '" is inactive and cannot perform any action.');
    END IF;

    g_user_id  := v_id;
    g_username := v_name;
    g_role     := v_role;

    DBMS_OUTPUT.PUT_LINE('Logged in as ' || v_name || ' (' || v_role || ').');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Unknown user "' || p_username || '".');
  END login;

  -- ---------------------------------------------------------------
  -- require_role: the access check every action calls first.
  -- Checks, in order:
  --   a) somebody is logged in
  --   b) the account is STILL active (an admin may have deactivated it
  --      after the login)                                       - rule 1
  --   c) the user's role is one of the allowed roles            - rule 2
  -- ---------------------------------------------------------------
  PROCEDURE require_role (p_roles IN VARCHAR2, p_action IN VARCHAR2) IS
    v_active  app_users.is_active%TYPE;
  BEGIN
    -- a) logged in?
    IF g_username IS NULL THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Nobody is logged in. Run pkg_security.login(''<username>'') first.');
    END IF;

    -- b) still active? (read again from the table, not from memory)
    SELECT is_active INTO v_active
    FROM   app_users
    WHERE  user_id = g_user_id;

    IF v_active = 'N' THEN
      logout;
      RAISE_APPLICATION_ERROR(-20001,
        'Rule 1: account "' || g_username || '" is inactive and cannot ' || p_action || '.');
    END IF;

    -- c) allowed role? (commas around the list stop 'ADMIN' matching inside another word)
    IF INSTR(',' || UPPER(REPLACE(p_roles, ' ')) || ',', ',' || g_role || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Rule 2: role ' || g_role || ' cannot ' || p_action
        || '. Allowed roles: ' || REPLACE(UPPER(p_roles), ',', ', ') || '.');
    END IF;
  END require_role;

  -- ---------------------------------------------------------------
  -- Who is logged in. When nobody is (e.g. a script run by the
  -- database user), the database user name is returned instead.
  -- ---------------------------------------------------------------
  FUNCTION current_username RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(g_username, LOWER(USER));
  END current_username;

  FUNCTION current_user_id RETURN NUMBER IS
  BEGIN
    RETURN g_user_id;
  END current_user_id;

  FUNCTION current_role RETURN VARCHAR2 IS
  BEGIN
    RETURN g_role;
  END current_role;

END pkg_security;
/

-- Compile check: no rows = good
SELECT name, type, line, text FROM user_errors WHERE name = 'PKG_SECURITY' ORDER BY line;

-- =====================================================================
-- 3. TESTS - run each block separately (highlight BEGIN ... / then F5)
--    Some are MEANT to fail: that proves the rule works.
-- =====================================================================

-- Test 1 (should WORK): an active inspector may record an inspection
BEGIN
  pkg_security.login('inspector1');
  pkg_security.require_role('INSPECTOR,ADMIN', 'record an inspection');
  DBMS_OUTPUT.PUT_LINE('Access granted to ' || pkg_security.current_username
                       || ' (' || pkg_security.current_role || ').');
END;
/

-- Test 2 (should FAIL, rule 2): a PUBLIC user may only view data
BEGIN
  pkg_security.login('public1');
  pkg_security.require_role('INSPECTOR,ADMIN', 'record an inspection');
END;
/

-- Test 3 (should FAIL, rule 1): an inactive account cannot even log in
BEGIN
  pkg_security.login('inspector2');
END;
/

-- Test 4 (should FAIL, rule 2): an inspector may not change score limits
BEGIN
  pkg_security.login('inspector1');
  pkg_security.require_role('ADMIN', 'change a score limit');
END;
/

-- Test 5 (should FAIL, rule 1): deactivated AFTER logging in
-- inspector1 logs in, then the account is switched off; the next action is refused.
BEGIN
  pkg_security.login('inspector1');
  UPDATE app_users SET is_active = 'N' WHERE username = 'inspector1';
  pkg_security.require_role('INSPECTOR,ADMIN', 'close an alert');
END;
/

-- Put inspector1 back to active after test 5 (Ctrl+Enter, then COMMIT)
UPDATE app_users SET is_active = 'Y' WHERE username = 'inspector1';
COMMIT;

-- Test 6 (should FAIL): nobody logged in
BEGIN
  pkg_security.logout;
  pkg_security.require_role('PUBLIC,INSPECTOR,ADMIN', 'view restaurants');
END;
/
