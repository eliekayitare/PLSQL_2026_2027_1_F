-- =====================================================================
-- Tactical Intelligence System
-- Phase 5 / Task 5.1 : Authentication - TIS_AUTH_PKG
--
-- Passwords are hashed by the application (PBKDF2-SHA256, 600,000
-- iterations, random salt - database/passwords.py) and checked HERE:
--   1. app: get_login_params(username)   -> 'pbkdf2_sha256$<iterations>$<salt>'
--   2. app: computes the candidate hash with the typed password
--   3. app: login(username, candidate)   -> Oracle compares with the stored
--      hash (which never leaves the database), records the attempt, and on
--      success stamps the session: DBMS_SESSION.SET_IDENTIFIER(username).
--      From then on tis_security_pkg.authorize knows who is acting.
--
-- Errors: ORA-20005 invalid username or password (same answer for an
-- unknown user - no username discovery), ORA-20006 account locked,
-- ORA-20001 inactive account (Rule 1).
-- Lockout thresholds are BUSINESS_RULES (changeable live by an ADMIN).
-- Every attempt is written to LOGIN_HISTORY in an AUTONOMOUS transaction,
-- so failures are kept even though the login raises an error.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase5/01_create_auth_pkg.sql
--     SQL> @sql/tests/test_auth_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A16
COLUMN object_type FORMAT A13
COLUMN rule_code   FORMAT A26
COLUMN error_name  FORMAT A16
COLUMN message     FORMAT A60
COLUMN action_code FORMAT A20

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
  FOR c IN (SELECT 1 FROM user_tab_columns WHERE table_name = 'APP_USERS' AND column_name = 'LOCKED_UNTIL') LOOP
    RAISE_APPLICATION_ERROR(-20110, 'This script was already applied (APP_USERS.LOCKED_UNTIL exists). Nothing was changed.');
  END LOOP;
END;
/

SPOOL docs/evidence/phase5/phase5_step01_auth_pkg.txt

PROMPT === 1. Schema additions ===
ALTER TABLE app_users ADD (locked_until TIMESTAMP);
COMMENT ON COLUMN app_users.locked_until IS 'Set after too many failed logins; login refused until this time (ORA-20006)';

INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('LOGIN_MAX_FAILED_ATTEMPTS', 5, 3, 10, 'attempts', 'Failed logins in a row that lock an account');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('LOGIN_LOCK_MINUTES', 15, 1, 1440, 'minutes', 'How long an account stays locked after too many failed logins');

INSERT INTO error_codes VALUES (20005, 'INVALID_LOGIN',  'Phase 5', 'Invalid username or password');
INSERT INTO error_codes VALUES (20006, 'ACCOUNT_LOCKED', 'Phase 5', 'The account is locked after too many failed logins');

INSERT INTO app_actions (action_code, description) VALUES ('CHANGE_OWN_PASSWORD', 'Change one''s own password');
INSERT INTO role_permissions (role_code, action_code)
SELECT role_code, 'CHANGE_OWN_PASSWORD' FROM app_roles;
COMMIT;

PROMPT === 2. TIS_AUTH_PKG ===
CREATE OR REPLACE PACKAGE tis_auth_pkg AUTHID DEFINER AS

  -- usernames are case-insensitive: ' Coach1 ' -> 'coach1' (public: SQL statements use it)
  FUNCTION norm_username(p_username IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;

  -- 'pbkdf2_sha256$<iterations>$<salt>' for the user. For an unknown user a
  -- fake salt is returned that is stable and looks real (no username discovery).
  FUNCTION get_login_params(p_username IN VARCHAR2) RETURN VARCHAR2;

  -- Signs the session in (CLIENT_IDENTIFIER) and returns the user_id, or
  -- raises ORA-20005 / ORA-20006 / ORA-20001. Every attempt is logged.
  FUNCTION login(p_username IN VARCHAR2, p_password_hash IN VARCHAR2) RETURN NUMBER;

  PROCEDURE logout;

  -- Who is signed in: NULL when nobody
  FUNCTION whoami_username  RETURN VARCHAR2;
  FUNCTION whoami_role      RETURN VARCHAR2;
  FUNCTION whoami_team_id   RETURN NUMBER;
  FUNCTION whoami_full_name RETURN VARCHAR2;

  -- First-run setup: creates the first ADMIN. Refused (ORA-20002) as soon
  -- as any ADMIN exists - from then on only an ADMIN creates users.
  FUNCTION bootstrap_first_admin(p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                                 p_password_hash IN VARCHAR2) RETURN NUMBER;

  -- ADMIN (MANAGE_USERS)
  FUNCTION create_user(p_username IN VARCHAR2, p_full_name IN VARCHAR2, p_role_code IN VARCHAR2,
                       p_team_id IN NUMBER, p_password_hash IN VARCHAR2) RETURN NUMBER;
  PROCEDURE set_user_status(p_username IN VARCHAR2, p_status IN VARCHAR2);
  PROCEDURE reset_password(p_username IN VARCHAR2, p_new_password_hash IN VARCHAR2);

  -- Any signed-in user (CHANGE_OWN_PASSWORD)
  PROCEDURE change_own_password(p_old_password_hash IN VARCHAR2, p_new_password_hash IN VARCHAR2);

END tis_auth_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_auth_pkg AS

  c_hash_pattern CONSTANT VARCHAR2(100) := '^pbkdf2_sha256\$[0-9]{5,7}\$[^$]{16,}\$[^$]{32,}$';

  FUNCTION rule(p_code IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT rule_value INTO v FROM business_rules WHERE rule_code = p_code;
    RETURN v;
  END rule;

  FUNCTION norm_username(p_username IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN LOWER(TRIM(p_username));
  END norm_username;

  -- Records ONE login attempt and its effect on the account, committed on
  -- its own: it survives the error the login is about to raise.
  PROCEDURE record_attempt(p_username IN VARCHAR2, p_user_id IN NUMBER,
                           p_success IN VARCHAR2, p_reason IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    -- read into variables: a private package function cannot be called inside SQL (PLS-00231)
    v_max_failed  NUMBER := rule('LOGIN_MAX_FAILED_ATTEMPTS');
    v_lock_mins   NUMBER := rule('LOGIN_LOCK_MINUTES');
  BEGIN
    INSERT INTO login_history (username_attempted, user_id, success, failure_reason)
    VALUES (SUBSTR(p_username, 1, 100), p_user_id, p_success, p_reason);

    IF p_user_id IS NOT NULL AND p_success = 'Y' THEN
      UPDATE app_users SET failed_attempts = 0, locked_until = NULL, last_login_at = SYSTIMESTAMP
      WHERE  user_id = p_user_id;
    ELSIF p_user_id IS NOT NULL AND p_reason = 'WRONG_PASSWORD' THEN
      UPDATE app_users
      SET    failed_attempts = LEAST(failed_attempts + 1, 99),
             locked_until    = CASE WHEN failed_attempts + 1 >= v_max_failed
                                    THEN SYSTIMESTAMP + NUMTODSINTERVAL(v_lock_mins, 'MINUTE')
                                    ELSE locked_until END
      WHERE  user_id = p_user_id;
    END IF;
    COMMIT;
  END record_attempt;

  FUNCTION get_login_params(p_username IN VARCHAR2) RETURN VARCHAR2 IS
    v_hash app_users.password_hash%TYPE;
    v_fake VARCHAR2(100);
  BEGIN
    SELECT password_hash INTO v_hash FROM app_users WHERE username = norm_username(p_username);
    RETURN SUBSTR(v_hash, 1, INSTR(v_hash, '$', 1, 3) - 1);        -- algorithm$iterations$salt
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      SELECT SUBSTR(UTL_RAW.CAST_TO_VARCHAR2(UTL_ENCODE.BASE64_ENCODE(
               STANDARD_HASH('tis-unknown-user:' || norm_username(p_username), 'SHA256'))), 1, 24)
      INTO   v_fake FROM dual;
      RETURN 'pbkdf2_sha256$600000$' || v_fake;
  END get_login_params;

  FUNCTION login(p_username IN VARCHAR2, p_password_hash IN VARCHAR2) RETURN NUMBER IS
    v_username app_users.username%TYPE := norm_username(p_username);
    v_user_id  app_users.user_id%TYPE;
    v_hash     app_users.password_hash%TYPE;
    v_status   app_users.status%TYPE;
    v_locked   app_users.locked_until%TYPE;
    v_failed   app_users.failed_attempts%TYPE;
  BEGIN
    DBMS_SESSION.CLEAR_IDENTIFIER;              -- a failed login never keeps an old identity

    BEGIN
      SELECT user_id, password_hash, status, locked_until, failed_attempts
      INTO   v_user_id, v_hash, v_status, v_locked, v_failed
      FROM   app_users WHERE username = v_username;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        record_attempt(v_username, NULL, 'N', 'UNKNOWN_USER');
        tis_security_pkg.raise_error(20005);
    END;

    IF v_status <> 'ACTIVE' THEN                                   -- Rule 1
      record_attempt(v_username, v_user_id, 'N', 'INACTIVE_ACCOUNT');
      tis_security_pkg.raise_error(20001, 'user "' || v_username || '"');
    END IF;

    IF v_locked > SYSTIMESTAMP THEN
      record_attempt(v_username, v_user_id, 'N', 'LOCKED');
      tis_security_pkg.raise_error(20006, 'try again after ' || TO_CHAR(v_locked, 'HH24:MI'));
    END IF;

    IF p_password_hash IS NULL OR p_password_hash <> v_hash THEN
      record_attempt(v_username, v_user_id, 'N', 'WRONG_PASSWORD');
      IF v_failed + 1 >= rule('LOGIN_MAX_FAILED_ATTEMPTS') THEN
        tis_security_pkg.raise_error(20006, 'too many failed attempts; locked for '
                                            || rule('LOGIN_LOCK_MINUTES') || ' minutes');
      END IF;
      tis_security_pkg.raise_error(20005);
    END IF;

    record_attempt(v_username, v_user_id, 'Y', NULL);
    DBMS_SESSION.SET_IDENTIFIER(v_username);
    RETURN v_user_id;
  END login;

  PROCEDURE logout IS
  BEGIN
    DBMS_SESSION.CLEAR_IDENTIFIER;
  END logout;

  FUNCTION whoami_username RETURN VARCHAR2 IS
  BEGIN
    RETURN tis_security_pkg.current_username;
  END whoami_username;

  FUNCTION whoami_role RETURN VARCHAR2 IS
    v app_users.role_code%TYPE;
  BEGIN
    SELECT role_code INTO v FROM app_users WHERE username = tis_security_pkg.current_username;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END whoami_role;

  FUNCTION whoami_team_id RETURN NUMBER IS
    v app_users.team_id%TYPE;
  BEGIN
    SELECT team_id INTO v FROM app_users WHERE username = tis_security_pkg.current_username;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END whoami_team_id;

  FUNCTION whoami_full_name RETURN VARCHAR2 IS
    v app_users.full_name%TYPE;
  BEGIN
    SELECT full_name INTO v FROM app_users WHERE username = tis_security_pkg.current_username;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END whoami_full_name;

  -- shared validation for new accounts (ORA-20003)
  PROCEDURE check_new_user(p_username IN VARCHAR2, p_role_code IN VARCHAR2,
                           p_team_id IN NUMBER, p_password_hash IN VARCHAR2) IS
    v_n NUMBER;
  BEGIN
    IF NOT REGEXP_LIKE(NVL(norm_username(p_username), ' '), '^[a-z][a-z0-9_.]{2,29}$') THEN
      tis_security_pkg.raise_error(20003, 'a username is 3-30 characters: lower-case letters, digits, "_" or ".", starting with a letter');
    END IF;
    SELECT COUNT(*) INTO v_n FROM app_users WHERE username = norm_username(p_username);
    IF v_n > 0 THEN
      tis_security_pkg.raise_error(20003, 'the username "' || norm_username(p_username) || '" is already taken');
    END IF;
    SELECT COUNT(*) INTO v_n FROM app_roles WHERE role_code = p_role_code;
    IF v_n = 0 THEN
      tis_security_pkg.raise_error(20003, 'unknown role "' || p_role_code || '"');
    END IF;
    IF p_role_code = 'COACH' AND p_team_id IS NULL THEN
      tis_security_pkg.raise_error(20003, 'a COACH must be linked to a club');
    END IF;
    IF p_team_id IS NOT NULL THEN
      SELECT COUNT(*) INTO v_n FROM teams WHERE team_id = p_team_id;
      IF v_n = 0 THEN
        tis_security_pkg.raise_error(20003, 'club ' || p_team_id || ' does not exist');
      END IF;
    END IF;
    IF NOT REGEXP_LIKE(NVL(p_password_hash, ' '), c_hash_pattern) THEN
      tis_security_pkg.raise_error(20003, 'the password must be hashed by the application (PBKDF2), never sent in plain text');
    END IF;
  END check_new_user;

  FUNCTION bootstrap_first_admin(p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                                 p_password_hash IN VARCHAR2) RETURN NUMBER IS
    v_admins NUMBER;
    v_id     app_users.user_id%TYPE;
  BEGIN
    -- (no LOCK TABLE: the session would hold it until commit, and the autonomous
    --  login logger, which also updates APP_USERS, would then wait for its own
    --  parent session - a self-deadlock. A one-time setup does not need it.)
    SELECT COUNT(*) INTO v_admins FROM app_users WHERE role_code = 'ADMIN';
    IF v_admins > 0 THEN
      tis_security_pkg.raise_error(20002, 'an ADMIN already exists; ask an administrator to create accounts');
    END IF;
    check_new_user(p_username, 'ADMIN', NULL, p_password_hash);
    IF TRIM(p_full_name) IS NULL THEN
      tis_security_pkg.raise_error(20003, 'the full name is required');
    END IF;
    INSERT INTO app_users (username, full_name, role_code, password_hash)
    VALUES (norm_username(p_username), SUBSTR(TRIM(p_full_name), 1, 100), 'ADMIN', p_password_hash)
    RETURNING user_id INTO v_id;
    RETURN v_id;
  END bootstrap_first_admin;

  FUNCTION create_user(p_username IN VARCHAR2, p_full_name IN VARCHAR2, p_role_code IN VARCHAR2,
                       p_team_id IN NUMBER, p_password_hash IN VARCHAR2) RETURN NUMBER IS
    v_admin NUMBER := tis_security_pkg.authorize('MANAGE_USERS');
    v_id    app_users.user_id%TYPE;
  BEGIN
    check_new_user(p_username, UPPER(p_role_code), p_team_id, p_password_hash);
    IF TRIM(p_full_name) IS NULL THEN
      tis_security_pkg.raise_error(20003, 'the full name is required');
    END IF;
    INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
    VALUES (norm_username(p_username), SUBSTR(TRIM(p_full_name), 1, 100), UPPER(p_role_code), p_password_hash, p_team_id)
    RETURNING user_id INTO v_id;
    RETURN v_id;
  END create_user;

  PROCEDURE set_user_status(p_username IN VARCHAR2, p_status IN VARCHAR2) IS
    v_admin NUMBER := tis_security_pkg.authorize('MANAGE_USERS');
  BEGIN
    IF UPPER(p_status) NOT IN ('ACTIVE', 'INACTIVE') OR p_status IS NULL THEN
      tis_security_pkg.raise_error(20003, 'status must be ACTIVE or INACTIVE');
    END IF;
    IF norm_username(p_username) = tis_security_pkg.current_username AND UPPER(p_status) = 'INACTIVE' THEN
      tis_security_pkg.raise_error(20003, 'you cannot deactivate your own account');
    END IF;
    UPDATE app_users SET status = UPPER(p_status) WHERE username = norm_username(p_username);
    IF SQL%ROWCOUNT = 0 THEN
      tis_security_pkg.raise_error(20003, 'user "' || norm_username(p_username) || '" does not exist');
    END IF;
  END set_user_status;

  PROCEDURE reset_password(p_username IN VARCHAR2, p_new_password_hash IN VARCHAR2) IS
    v_admin NUMBER := tis_security_pkg.authorize('MANAGE_USERS');
  BEGIN
    IF NOT REGEXP_LIKE(NVL(p_new_password_hash, ' '), c_hash_pattern) THEN
      tis_security_pkg.raise_error(20003, 'the password must be hashed by the application (PBKDF2), never sent in plain text');
    END IF;
    UPDATE app_users
    SET    password_hash = p_new_password_hash, failed_attempts = 0, locked_until = NULL,
           password_changed_at = SYSTIMESTAMP
    WHERE  username = norm_username(p_username);
    IF SQL%ROWCOUNT = 0 THEN
      tis_security_pkg.raise_error(20003, 'user "' || norm_username(p_username) || '" does not exist');
    END IF;
  END reset_password;

  PROCEDURE change_own_password(p_old_password_hash IN VARCHAR2, p_new_password_hash IN VARCHAR2) IS
    v_user_id NUMBER := tis_security_pkg.authorize('CHANGE_OWN_PASSWORD');
    v_hash    app_users.password_hash%TYPE;
  BEGIN
    SELECT password_hash INTO v_hash FROM app_users WHERE user_id = v_user_id FOR UPDATE;
    IF p_old_password_hash IS NULL OR p_old_password_hash <> v_hash THEN
      tis_security_pkg.raise_error(20005, 'the current password is not correct');
    END IF;
    IF NOT REGEXP_LIKE(NVL(p_new_password_hash, ' '), c_hash_pattern) THEN
      tis_security_pkg.raise_error(20003, 'the new password must be hashed by the application (PBKDF2)');
    END IF;
    UPDATE app_users SET password_hash = p_new_password_hash, password_changed_at = SYSTIMESTAMP
    WHERE  user_id = v_user_id;
  END change_own_password;

END tis_auth_pkg;
/

SHOW ERRORS PACKAGE tis_auth_pkg
SHOW ERRORS PACKAGE BODY tis_auth_pkg

GRANT EXECUTE ON tis_auth_pkg TO tis_app_role;

PROMPT === 3. Verification ===
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'TIS_AUTH_PKG' ORDER BY object_type;
SELECT rule_code, rule_value, min_value, max_value, unit FROM business_rules
WHERE  rule_code LIKE 'LOGIN%' ORDER BY rule_code;
SELECT error_number, error_name, message FROM error_codes WHERE error_number IN (20005, 20006);
SELECT role_code, action_code FROM role_permissions WHERE action_code = 'CHANGE_OWN_PASSWORD' ORDER BY role_code;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_auth_pkg.sql ===
