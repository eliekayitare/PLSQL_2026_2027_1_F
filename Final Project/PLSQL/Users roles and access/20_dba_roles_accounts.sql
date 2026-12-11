-- STEP 2 / part A. Run as SYSTEM (or another DBA) connected to the container that holds your project (see the ACCEPT question below). Run Script (F5).
-- Creates the two Oracle roles and the two connection accounts the website will use, and lets the owner account create the session context.
-- CHANGE THE PASSWORDS below before you use this for anything but local testing.
-- Ask for the pluggable database (PDB) that holds your EKDEV account. To see its name, run:  SELECT name, open_mode FROM v$pdbs;
-- SYSTEM is a common user, so this file also works when you are connected to the root (the SYSTEM DB connection): it switches into the PDB itself.
ACCEPT pdb_name CHAR PROMPT 'Name of your PDB (see v$pdbs, e.g. EKPDB): '
-- Stops at the first real error, and refuses to run in the wrong place.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN EXECUTE IMMEDIATE 'ALTER SESSION SET CONTAINER = &pdb_name'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN
  IF SYS_CONTEXT('USERENV','CON_NAME') <> UPPER('&pdb_name') THEN
    RAISE_APPLICATION_ERROR(-20000, 'Wrong container: could not switch into &pdb_name. Check the name with SELECT name FROM v$pdbs.');
  END IF;
  IF SYS_CONTEXT('USERENV','SESSION_USER') NOT IN ('SYSTEM','SYS') THEN
    RAISE_APPLICATION_ERROR(-20000, 'Wrong account: connect as SYSTEM and run this file again.');
  END IF;
END;
/
SELECT SYS_CONTEXT('USERENV','CON_NAME') AS container, SYS_CONTEXT('USERENV','SESSION_USER') AS connected_as FROM dual;
-- The owner of the advisor tables and packages is the account that runs the project scripts (the error report showed it is EKDEV).
-- If yours is different, change the next line only.
DEFINE app_owner = EKDEV
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM dba_users WHERE username = UPPER('&app_owner');
  IF n = 0 THEN RAISE_APPLICATION_ERROR(-20000, 'The owner account &app_owner does not exist in this container.'); END IF;
END;
/
GRANT CREATE ANY CONTEXT TO &app_owner;

BEGIN EXECUTE IMMEDIATE 'DROP USER outage_guest CASCADE'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1918 THEN RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP USER outage_admin CASCADE'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1918 THEN RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP ROLE role_advisor_guest'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1919 THEN RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP ROLE role_advisor_admin'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1919 THEN RAISE; END IF; END;
/
CREATE ROLE role_advisor_guest;
CREATE ROLE role_advisor_admin;
-- an administrator can do everything a guest can
GRANT role_advisor_guest TO role_advisor_admin;

-- Connection accounts: they own nothing and have no table privileges. They can only run the packages granted to their role.
CREATE USER outage_guest IDENTIFIED BY "Guest_2026";
CREATE USER outage_admin IDENTIFIED BY "Admin_2026";
GRANT CREATE SESSION TO outage_guest;
GRANT CREATE SESSION TO outage_admin;
GRANT role_advisor_guest TO outage_guest;
GRANT role_advisor_admin TO outage_admin;

SELECT username FROM dba_users WHERE username IN ('OUTAGE_GUEST','OUTAGE_ADMIN') ORDER BY 1;
SELECT role FROM dba_roles WHERE role LIKE 'ROLE_ADVISOR%' ORDER BY 1;