-- =====================================================================
-- 04_security.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR
-- Creates package CM_SECURITY_PKG. Every action in the system (from the
-- website or typed in SQL Developer) starts by calling CHECK_USER, so
-- the same rules are enforced everywhere:
--
--   Rule 1  An unknown username cannot do anything          (ORA-20101)
--   Rule 2  An INACTIVE user cannot do anything             (ORA-20102)
--   Rule 3  Each action is allowed only for certain roles   (ORA-20103)
--   Rule 4  A health officer can only see their own country (ORA-20104)
--
-- It also remembers who is acting (CURRENT_APP_USER), so the history
-- triggers can record the person's name, not just the database account.
-- =====================================================================

CREATE OR REPLACE PACKAGE cm_security_pkg AS

  -- ---------------------------------------------------------------
  -- Custom exceptions (callers can catch them by name)
  -- ---------------------------------------------------------------
  e_unknown_user  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_user,  -20101);
  e_inactive_user EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive_user, -20102);
  e_not_allowed   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_allowed,   -20103);
  e_other_country EXCEPTION;  PRAGMA EXCEPTION_INIT(e_other_country, -20104);

  -- Role lists used by the other packages
  c_analyst      CONSTANT VARCHAR2(30) := 'ANALYST';
  c_admin        CONSTANT VARCHAR2(30) := 'ADMIN';
  c_officer      CONSTANT VARCHAR2(30) := 'OFFICER';
  c_any_role     CONSTANT VARCHAR2(30) := 'ANALYST,OFFICER,ADMIN';

  -- Checks that the user exists, is active and has one of the allowed
  -- roles (comma-separated, e.g. 'ANALYST,ADMIN'). Returns the user's row
  -- and remembers them as the current user.
  FUNCTION check_user (p_username      IN VARCHAR2,
                       p_allowed_roles IN VARCHAR2) RETURN app_users%ROWTYPE;

  -- Stops a health officer from seeing another country's data.
  -- Analysts and admins may see every country.
  PROCEDURE check_country (p_user IN app_users%ROWTYPE, p_country_code IN VARCHAR2);

  -- Who is acting right now: the app user if one has been checked,
  -- otherwise the database account (e.g. CANCER_MONITOR).
  FUNCTION current_app_user RETURN VARCHAR2;

  -- Log in: checks the user and prints who they are (for SQL Developer).
  PROCEDURE login (p_username IN VARCHAR2);

END cm_security_pkg;
/

CREATE OR REPLACE PACKAGE BODY cm_security_pkg AS

  g_current_user app_users.username%TYPE;   -- remembered between calls

  -- Readable role names for error messages, e.g. 'Ministry analyst, Administrator'
  FUNCTION role_names (p_roles IN VARCHAR2) RETURN VARCHAR2 IS
    v_names VARCHAR2(400);
  BEGIN
    SELECT LISTAGG(role_name, ', ') WITHIN GROUP (ORDER BY role_name)
    INTO   v_names
    FROM   roles
    WHERE  INSTR(',' || p_roles || ',', ',' || role_code || ',') > 0;
    RETURN v_names;
  END role_names;

  FUNCTION check_user (p_username      IN VARCHAR2,
                       p_allowed_roles IN VARCHAR2) RETURN app_users%ROWTYPE IS
    v_user app_users%ROWTYPE;
  BEGIN
    -- Rule 1: the user must exist
    BEGIN
      SELECT * INTO v_user
      FROM   app_users
      WHERE  username = LOWER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20101,
          'Unknown user "' || p_username || '".');
    END;

    -- Rule 2: the account must be active
    IF v_user.is_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20102,
        'Account "' || v_user.username || '" is inactive. Inactive users cannot perform any action.');
    END IF;

    -- Rule 3: the role must be allowed for this action
    IF INSTR(',' || p_allowed_roles || ',', ',' || v_user.role_code || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20103,
        'Access denied: "' || v_user.username || '" is a ' || role_names(v_user.role_code)
        || '. This action is only for: ' || role_names(p_allowed_roles) || '.');
    END IF;

    g_current_user := v_user.username;
    RETURN v_user;
  END check_user;

  PROCEDURE check_country (p_user IN app_users%ROWTYPE, p_country_code IN VARCHAR2) IS
    v_name countries.country_name%TYPE;
  BEGIN
    -- Rule 4: an officer may only see their own country
    IF p_user.role_code = c_officer
       AND (p_country_code IS NULL OR UPPER(p_country_code) <> p_user.country_code) THEN
      SELECT country_name INTO v_name FROM countries WHERE country_code = p_user.country_code;
      RAISE_APPLICATION_ERROR(-20104,
        'Access denied: you can only view data for your own country (' || v_name || ').');
    END IF;
  END check_country;

  FUNCTION current_app_user RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(g_current_user, USER);
  END current_app_user;

  PROCEDURE login (p_username IN VARCHAR2) IS
    v_user    app_users%ROWTYPE;
    v_country countries.country_name%TYPE;
  BEGIN
    v_user := check_user(p_username, c_any_role);
    IF v_user.country_code IS NOT NULL THEN
      SELECT country_name INTO v_country FROM countries WHERE country_code = v_user.country_code;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Logged in: ' || v_user.full_name || ' (' || v_user.username || ')'
                         || ' | role: ' || role_names(v_user.role_code)
                         || CASE WHEN v_country IS NOT NULL THEN ' | country: ' || v_country END);
  END login;

END cm_security_pkg;
/

-- ---------------------------------------------------------------------
-- Test: one allowed login and the four kinds of refusal
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  v_user app_users%ROWTYPE;

  PROCEDURE try (p_label IN VARCHAR2, p_username IN VARCHAR2,
                 p_roles IN VARCHAR2, p_country IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, p_roles);
    IF p_country IS NOT NULL THEN
      cm_security_pkg.check_country(v_user, p_country);
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK      ' || p_label);
  EXCEPTION
    WHEN cm_security_pkg.e_unknown_user
      OR cm_security_pkg.e_inactive_user
      OR cm_security_pkg.e_not_allowed
      OR cm_security_pkg.e_other_country THEN
      DBMS_OUTPUT.PUT_LINE('BLOCKED ' || p_label || CHR(10) || '        ' || SQLERRM);
  END try;
BEGIN
  cm_security_pkg.login('officer_rwa');
  DBMS_OUTPUT.PUT_LINE('');
  try('analyst loads data',                 'analyst',     cm_security_pkg.c_analyst);
  try('officer_rwa views Rwanda',           'officer_rwa', cm_security_pkg.c_any_role, 'RWA');
  try('unknown user',                       'nobody',      cm_security_pkg.c_any_role);
  try('inactive officer_old',               'officer_old', cm_security_pkg.c_any_role);
  try('officer_rwa tries to load data',     'officer_rwa', cm_security_pkg.c_analyst);
  try('officer_rwa tries to view Kenya',    'officer_rwa', cm_security_pkg.c_any_role, 'KEN');
END;
/
