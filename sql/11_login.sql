-- =====================================================================
-- 11_login.sql  Land Parcel Tracker - login for the website
-- Adds a password to every user and a package that checks it in PL/SQL.
-- Passwords are never stored as text: only their SHA-256 hash is kept.
-- Run as land_db. SQL Developer asks for one demo password, which is
-- given to every existing user; nothing secret is written in this file.
-- =====================================================================
SET SERVEROUTPUT ON

-- 1. Password column (skipped if it already exists)
DECLARE
  v_count PLS_INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM user_tab_columns
   WHERE table_name = 'APP_USER' AND column_name = 'PASSWORD_HASH';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE app_user ADD (password_hash VARCHAR2(64))';
    DBMS_OUTPUT.PUT_LINE('Column APP_USER.PASSWORD_HASH added.');
  END IF;
END;
/

-- 2. Login package
CREATE OR REPLACE PACKAGE pkg_auth AS
  c_min_length CONSTANT PLS_INTEGER := 6;   -- shortest password allowed

  -- Returns the username when the login is correct; otherwise raises
  -- ORA-20015 (wrong username or password) or ORA-20002 (inactive account).
  FUNCTION  login (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2;

  -- Administrator: set or reset a user's password (permission MANAGE_USERS).
  PROCEDURE set_password (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_password IN VARCHAR2);
END pkg_auth;
/

CREATE OR REPLACE PACKAGE BODY pkg_auth AS

  -- STANDARD_HASH exists only in SQL, so it is called through a SELECT
  FUNCTION pw_hash (p_password IN VARCHAR2) RETURN VARCHAR2 IS
    v_hash VARCHAR2(64);
  BEGIN
    SELECT RAWTOHEX(STANDARD_HASH(p_password, 'SHA256')) INTO v_hash FROM dual;
    RETURN v_hash;
  END pw_hash;


  FUNCTION login (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2 IS
    v_username app_user.username%TYPE;
    v_active   app_user.is_active%TYPE;
    v_hash     app_user.password_hash%TYPE;
  BEGIN
    BEGIN
      SELECT username, is_active, password_hash
        INTO v_username, v_active, v_hash
        FROM app_user
       WHERE LOWER(username) = LOWER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20015, 'Wrong username or password.');
    END;

    -- same message for an unknown user and a wrong password, so nobody can guess usernames
    IF v_hash IS NULL OR p_password IS NULL OR v_hash <> pw_hash(p_password) THEN
      RAISE_APPLICATION_ERROR(-20015, 'Wrong username or password.');
    END IF;

    IF v_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20002, 'Account "' || v_username || '" is inactive. Contact the administrator.');
    END IF;

    RETURN v_username;
  END login;


  PROCEDURE set_password (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_password IN VARCHAR2) IS
    v_hash VARCHAR2(64);
  BEGIN
    pkg_access.check_access(p_admin, 'MANAGE_USERS');

    IF p_password IS NULL OR LENGTH(p_password) < c_min_length THEN
      RAISE_APPLICATION_ERROR(-20014, 'Invalid value: the password must have at least ' ||
                                      c_min_length || ' characters.');
    END IF;

    v_hash := pw_hash(p_password);
    UPDATE app_user
       SET password_hash = v_hash
     WHERE LOWER(username) = LOWER(TRIM(p_username));

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20001, 'User "' || p_username || '" does not exist.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('OK: password of user ' || LOWER(TRIM(p_username)) || ' was set.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END set_password;

END pkg_auth;
/

-- 3. Give every user that has no password yet the demo password you type now
DECLARE
  v_demo VARCHAR2(100) := '&demo_password';
BEGIN
  UPDATE app_user
     SET password_hash = RAWTOHEX(STANDARD_HASH(v_demo, 'SHA256'))
   WHERE password_hash IS NULL;
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' user(s) received the demo password.');
  COMMIT;
END;
/

-- 4. Checks
SELECT username, is_active,
       CASE WHEN password_hash IS NULL THEN 'no' ELSE 'yes' END AS has_password
FROM app_user ORDER BY username;
-- expected: every user has_password = yes

SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'PKG_AUTH';
-- expected: PACKAGE and PACKAGE BODY, both VALID

SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- expected: no rows selected
