-- =====================================================================
-- Tactical Intelligence System
-- Phase 4 / Task 4.1 : Error catalogue + TIS_SECURITY_PKG (Rules 1 and 2)
--
--   ERROR_CODES       catalogue of every custom error the system raises,
--                     queryable (the Streamlit app can show it)
--   TIS_SECURITY_PKG  "who is acting, and may they do this?"
--
-- How PL/SQL knows the person behind a call (design decision A):
--   the app always connects as TACTICAL_APP; after a successful login
--   (Phase 5) the session is stamped with the app username in Oracle's
--   CLIENT_IDENTIFIER. Every protected procedure calls
--   tis_security_pkg.authorize('<ACTION>'), which
--     1. finds the signed-in user          -> ORA-20002 if none / unknown
--     2. checks the user is ACTIVE         -> ORA-20001 (Rule 1)
--     3. checks ROLE_PERMISSIONS           -> ORA-20002 (Rule 2)
--   Status and permissions are read at call time, so deactivating a user
--   or changing a permission takes effect immediately.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase4/01_create_security_pkg.sql
--     SQL> @sql/tests/test_security_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN error_name    FORMAT A26
COLUMN area          FORMAT A14
COLUMN message       FORMAT A80 WORD_WRAPPED
COLUMN object_name   FORMAT A18
COLUMN object_type   FORMAT A13

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
  FOR c IN (SELECT 1 FROM user_tables WHERE table_name = 'ERROR_CODES') LOOP
    RAISE_APPLICATION_ERROR(-20110, 'ERROR_CODES already exists: this script was already run. Nothing was changed.');
  END LOOP;
END;
/

SPOOL docs/evidence/phase4/phase4_step01_security_pkg.txt

PROMPT === 1. ERROR_CODES: the catalogue of custom errors ===
CREATE TABLE error_codes (
  error_number  NUMBER(5)      CONSTRAINT pk_error_codes PRIMARY KEY
                               CONSTRAINT ck_error_codes_range CHECK (error_number BETWEEN 20000 AND 20999),
  error_name    VARCHAR2(30)   CONSTRAINT nn_error_codes_name NOT NULL
                               CONSTRAINT uk_error_codes_name UNIQUE,
  area          VARCHAR2(20)   CONSTRAINT nn_error_codes_area NOT NULL,
  message       VARCHAR2(300)  CONSTRAINT nn_error_codes_message NOT NULL
);

COMMENT ON TABLE error_codes IS 'Every custom ORA-20xxx error the system raises, with its meaning';

INSERT INTO error_codes VALUES (20001, 'USER_INACTIVE',      'Rule 1',     'The user account is INACTIVE and cannot perform any action');
INSERT INTO error_codes VALUES (20002, 'NOT_AUTHORIZED',     'Rule 2',     'The user is not signed in, or their role is not allowed to perform this action');
INSERT INTO error_codes VALUES (20003, 'INVALID_INPUT',      'Rules',      'A value given to a procedure breaks a business rule');
INSERT INTO error_codes VALUES (20004, 'PLAYER_UNAVAILABLE', 'Rule 5',     'A SUSPENDED or INJURED player cannot be put in a lineup');
INSERT INTO error_codes VALUES (20009, 'UNKNOWN_ACTION',     'Programming','A procedure asked for an action code that is not in APP_ACTIONS');
INSERT INTO error_codes VALUES (20101, 'ETL_RUN_IN_PROGRESS','ETL',        'A run for this source is already RUNNING');
INSERT INTO error_codes VALUES (20102, 'ETL_RUN_NOT_OPEN',   'ETL',        'The ETL run does not exist or is not RUNNING');
INSERT INTO error_codes VALUES (20103, 'ETL_UNKNOWN_SOURCE', 'ETL',        'Unknown data source');
INSERT INTO error_codes VALUES (20104, 'ETL_MISSING_ARGUMENT','ETL',       'A required argument is missing');
INSERT INTO error_codes VALUES (20105, 'ETL_WRONG_RUN',      'ETL',        'The step needs a RUNNING run of another source');
INSERT INTO error_codes VALUES (20106, 'ETL_TEAM_IN_USE',    'ETL',        'A duplicate team spelling cannot be merged after matches use it');
INSERT INTO error_codes VALUES (20107, 'ETL_COUNTS_DISAGREE','ETL',        'Staged, registered and checked row counts disagree');
INSERT INTO error_codes VALUES (20108, 'ETL_CANNOT_VOID',    'ETL',        'Only a SUCCESS run can be voided, with a reason');
INSERT INTO error_codes VALUES (20111, 'ETL_AMBIGUOUS_LINK', 'ETL',        'A Transfermarkt club cannot be linked to one team with clear evidence');
INSERT INTO error_codes VALUES (20900, 'WRONG_ACCOUNT',      'Scripts',    'An installation script was run as the wrong account or in the wrong container');
INSERT INTO error_codes VALUES (20903, 'TESTS_FAILED',       'Scripts',    'At least one automated test failed');
INSERT INTO error_codes VALUES (20110, 'ALREADY_APPLIED',    'Scripts',    'A one-time script was already applied; nothing was changed');
COMMIT;

PROMPT === 2. TIS_SECURITY_PKG ===
CREATE OR REPLACE PACKAGE tis_security_pkg AUTHID DEFINER AS

  e_user_inactive   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_user_inactive,  -20001);
  e_not_authorized  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_authorized, -20002);
  e_invalid_input   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_input,  -20003);
  e_unknown_action  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_action, -20009);

  -- Raise a catalogued error: 'ORA-2000n: <catalogue message>: <detail>'
  PROCEDURE raise_error(p_error_number IN NUMBER, p_detail IN VARCHAR2 DEFAULT NULL);

  -- The app username this session is signed in as (NULL = not signed in)
  FUNCTION current_username RETURN VARCHAR2;

  -- THE check every protected procedure starts with. Returns the acting
  -- user's id, or raises ORA-20002 (not signed in / unknown user / role not
  -- allowed), ORA-20001 (inactive user) or ORA-20009 (unknown action).
  FUNCTION authorize(p_action_code IN VARCHAR2) RETURN NUMBER;

  -- 'Y' / 'N' without raising (for menus: show only what a user may do)
  FUNCTION can(p_user_id IN NUMBER, p_action_code IN VARCHAR2) RETURN VARCHAR2;

END tis_security_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_security_pkg AS

  PROCEDURE raise_error(p_error_number IN NUMBER, p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_message error_codes.message%TYPE;
  BEGIN
    SELECT message INTO v_message FROM error_codes WHERE error_number = p_error_number;
    RAISE_APPLICATION_ERROR(-p_error_number,
      SUBSTR(v_message || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END, 1, 2000));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-p_error_number, NVL(p_detail, 'Error ' || p_error_number));
  END raise_error;

  FUNCTION current_username RETURN VARCHAR2 IS
  BEGIN
    RETURN SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER');
  END current_username;

  FUNCTION authorize(p_action_code IN VARCHAR2) RETURN NUMBER IS
    v_username  app_users.username%TYPE := current_username;
    v_user_id   app_users.user_id%TYPE;
    v_status    app_users.status%TYPE;
    v_role      app_users.role_code%TYPE;
    v_known     NUMBER;
    v_allowed   NUMBER;
  BEGIN
    -- the action must exist (a typo in a procedure must not silently deny/allow)
    SELECT COUNT(*) INTO v_known FROM app_actions WHERE action_code = p_action_code;
    IF v_known = 0 THEN
      raise_error(20009, 'action "' || p_action_code || '"');
    END IF;

    -- 1. who is acting?
    IF v_username IS NULL THEN
      raise_error(20002, 'nobody is signed in to this session');
    END IF;
    BEGIN
      SELECT user_id, status, role_code INTO v_user_id, v_status, v_role
      FROM   app_users WHERE username = v_username;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_error(20002, 'unknown user "' || v_username || '"');
    END;

    -- 2. Rule 1: an INACTIVE user is blocked from EVERY action
    IF v_status <> 'ACTIVE' THEN
      raise_error(20001, 'user "' || v_username || '"');
    END IF;

    -- 3. Rule 2: the role must be granted this action
    SELECT COUNT(*) INTO v_allowed
    FROM   role_permissions WHERE role_code = v_role AND action_code = p_action_code;
    IF v_allowed = 0 THEN
      raise_error(20002, 'role ' || v_role || ' of user "' || v_username || '" may not ' || p_action_code);
    END IF;

    RETURN v_user_id;
  END authorize;

  FUNCTION can(p_user_id IN NUMBER, p_action_code IN VARCHAR2) RETURN VARCHAR2 IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
    FROM   app_users u JOIN role_permissions rp ON rp.role_code = u.role_code
    WHERE  u.user_id = p_user_id AND u.status = 'ACTIVE' AND rp.action_code = p_action_code;
    RETURN CASE WHEN v_n > 0 THEN 'Y' ELSE 'N' END;
  END can;

END tis_security_pkg;
/

SHOW ERRORS PACKAGE tis_security_pkg
SHOW ERRORS PACKAGE BODY tis_security_pkg

PROMPT === 3. Verification ===
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('TIS_SECURITY_PKG', 'ERROR_CODES') ORDER BY object_name, object_type;

SELECT error_number, error_name, area, message FROM error_codes ORDER BY error_number;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_security_pkg.sql ===
