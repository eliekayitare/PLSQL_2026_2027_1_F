-- 04_access_rules.sql | Roles, access checks and error codes of the business rules
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
-- Run in LAND_DB AFTER 03_pkg_load.sql has loaded the data (EXEC pkg_load.load_s2).
-- Run this file ONCE. If you run it again, the ALTER lines give "already exists" errors (harmless).

---------------------------------------------------------------
-- A. SMALL CHANGES TO THE TABLES
---------------------------------------------------------------
-- A landowner is linked to the household (owner) whose parcels he or she can see
ALTER TABLE app_user ADD (household_id NUMBER);
ALTER TABLE app_user ADD CONSTRAINT fk_app_user_household FOREIGN KEY (household_id) REFERENCES household (household_id);

-- A parcel with an open dispute gets the status DISPUTED (set by a trigger)
ALTER TABLE parcel DROP CONSTRAINT ck_parcel_status;
ALTER TABLE parcel ADD CONSTRAINT ck_parcel_status CHECK (status IN ('ACTIVE','INACTIVE','DISPUTED'));

---------------------------------------------------------------
-- B. MORE PERMISSIONS AND USERS
---------------------------------------------------------------
INSERT INTO role_permission SELECT role_id, 'VIEW_REPORT'      FROM role WHERE role_name = 'Land Officer';
INSERT INTO role_permission SELECT role_id, 'VIEW_REPORT'      FROM role WHERE role_name = 'Administrator';
INSERT INTO role_permission SELECT role_id, 'VIEW_HISTORY'     FROM role WHERE role_name = 'Administrator';
INSERT INTO role_permission SELECT role_id, 'REQUEST_TRANSFER' FROM role WHERE role_name = 'Landowner';

-- account that owns the registrations imported from the survey (nobody can log in with it: inactive)
INSERT INTO app_user (username, full_name, role_id, is_active)
  SELECT 'system_import', 'Survey import (no login)', role_id, 'N' FROM role WHERE role_name = 'Administrator';

-- landowner owner1 owns a household that has an open dispute (good for the demo)
UPDATE app_user
   SET household_id = (SELECT household_id
                         FROM (SELECT p.household_id
                                 FROM parcel p JOIN dispute d ON d.parcel_id = p.parcel_id AND d.status = 'OPEN'
                                ORDER BY p.household_id)
                        WHERE ROWNUM = 1)
 WHERE username = 'owner1';

---------------------------------------------------------------
-- C. DATA FROM THE SURVEY THAT THE RULES NEED
---------------------------------------------------------------
-- parcels the survey says are registered get one ACTIVE registration (rule 3)
INSERT INTO registration (parcel_id, household_id, registered_by, status)
  SELECT p.parcel_id, p.household_id, (SELECT user_id FROM app_user WHERE username = 'system_import'), 'ACTIVE'
    FROM parcel p
   WHERE p.is_registered = 'Y';

-- parcels with an open dispute are DISPUTED (rule 4)
UPDATE parcel p
   SET status = 'DISPUTED'
 WHERE EXISTS (SELECT 1 FROM dispute d WHERE d.parcel_id = p.parcel_id AND d.status = 'OPEN');

COMMIT;

---------------------------------------------------------------
-- D. RULE ERRORS (custom exceptions with clear messages)
---------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rules AS
  -- open disputes in one sector that raise an alert
  c_alert_threshold CONSTANT NUMBER := 10;

  e_user_not_found      EXCEPTION;  PRAGMA EXCEPTION_INIT (e_user_not_found,      -20001);
  e_user_inactive       EXCEPTION;  PRAGMA EXCEPTION_INIT (e_user_inactive,       -20002);
  e_not_allowed         EXCEPTION;  PRAGMA EXCEPTION_INIT (e_not_allowed,         -20003);
  e_invalid_area        EXCEPTION;  PRAGMA EXCEPTION_INIT (e_invalid_area,        -20004);  -- rule 1
  e_missing_data        EXCEPTION;  PRAGMA EXCEPTION_INIT (e_missing_data,        -20005);  -- rule 2
  e_already_registered  EXCEPTION;  PRAGMA EXCEPTION_INIT (e_already_registered,  -20006);  -- rule 3
  e_parcel_in_dispute   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_parcel_in_dispute,   -20007);  -- rule 4
  e_parcel_not_found    EXCEPTION;  PRAGMA EXCEPTION_INIT (e_parcel_not_found,    -20008);  -- rule 6
  e_dispute_not_found   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_dispute_not_found,   -20009);
  e_closed_needs_date   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_closed_needs_date,   -20010);  -- rule 6
  e_dispute_closed      EXCEPTION;  PRAGMA EXCEPTION_INIT (e_dispute_closed,      -20011);
  e_not_owner           EXCEPTION;  PRAGMA EXCEPTION_INIT (e_not_owner,           -20012);
  e_duplicate           EXCEPTION;  PRAGMA EXCEPTION_INIT (e_duplicate,           -20013);
  e_invalid_value       EXCEPTION;  PRAGMA EXCEPTION_INIT (e_invalid_value,       -20014);
END pkg_rules;
/

---------------------------------------------------------------
-- E. USERS, ROLES AND ACCESS (rule 5)
---------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_access AS
  -- Stops with a clear error if the user does not exist, is inactive, or the role may not do p_action
  PROCEDURE check_access (p_username IN VARCHAR2, p_action IN VARCHAR2);
  FUNCTION  user_id_of   (p_username IN VARCHAR2) RETURN NUMBER;
  -- the person who is doing the action (used by the history triggers)
  FUNCTION  current_actor RETURN VARCHAR2;
  PROCEDURE clear_actor;
END pkg_access;
/

CREATE OR REPLACE PACKAGE BODY pkg_access AS

  g_actor VARCHAR2(30);

  FUNCTION user_id_of (p_username IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    SELECT user_id INTO v_id FROM app_user WHERE LOWER (username) = LOWER (TRIM (p_username));
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END user_id_of;

  PROCEDURE check_access (p_username IN VARCHAR2, p_action IN VARCHAR2) IS
    v_id     NUMBER;
    v_active CHAR (1);
    v_role   VARCHAR2 (30);
    v_n      NUMBER;
  BEGIN
    g_actor := NULL;
    BEGIN
      SELECT u.user_id, u.is_active, r.role_name
        INTO v_id, v_active, v_role
        FROM app_user u JOIN role r ON r.role_id = u.role_id
       WHERE LOWER (u.username) = LOWER (TRIM (p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR (-20001, 'Access denied: user "' || p_username || '" does not exist.');
    END;

    IF v_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR (-20002, 'Access denied: the account of "' || p_username || '" is inactive.');
    END IF;

    SELECT COUNT (*) INTO v_n
      FROM role_permission rp
     WHERE rp.role_id = (SELECT role_id FROM app_user WHERE user_id = v_id)
       AND rp.action_name = p_action;

    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20003, 'Access denied: role "' || v_role || '" is not allowed to do ' || p_action || '.');
    END IF;

    g_actor := LOWER (TRIM (p_username));
  END check_access;

  FUNCTION current_actor RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL (g_actor, SYS_CONTEXT ('USERENV', 'SESSION_USER'));
  END current_actor;

  PROCEDURE clear_actor IS
  BEGIN
    g_actor := NULL;
  END clear_actor;

END pkg_access;
/

---------------------------------------------------------------
-- F. CHECKS
---------------------------------------------------------------
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- expected: no rows selected

SELECT 'REGISTRATION' t, COUNT (*) n FROM registration UNION ALL
SELECT 'PARCEL DISPUTED', COUNT (*) FROM parcel WHERE status = 'DISPUTED' UNION ALL
SELECT 'APP_USER', COUNT (*) FROM app_user UNION ALL
SELECT 'ROLE_PERMISSION', COUNT (*) FROM role_permission UNION ALL
SELECT 'OWNER1 HAS HOUSEHOLD', COUNT (household_id) FROM app_user WHERE username = 'owner1';
-- expected: 3476, 100, 5, 12, 1
