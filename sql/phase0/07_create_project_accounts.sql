-- =====================================================================
-- Tactical Intelligence System
-- Phase 0 / Step 0.4 (part 2) : Create the project database accounts
--
--   TACTICAL_ADMIN : schema owner (all project objects live here)
--   TACTICAL_APP   : application backend (Python ETL + Streamlit)
--   AI_READER      : read-only AI assistant account (V_AI_* views only)
--
-- Run AS TIS_PDB_ADMIN (not SYS), from the project folder:
--     sqlplus tis_pdb_admin@//DESKTOP-6K26L23:1521/tactical_intelligence_system
--     SQL> @sql\phase0\07_create_project_accounts.sql
--
-- You will be asked for each password twice (hidden). Passwords are
-- never echoed or spooled. Do NOT use quotes, @ / & or spaces in them.
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE

SET ECHO ON
SET DEFINE OFF
SET VERIFY OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN username           FORMAT A16
COLUMN account_status     FORMAT A15
COLUMN profile            FORMAT A22
COLUMN default_tablespace FORMAT A18
COLUMN tablespace_name    FORMAT A15
COLUMN grantee            FORMAT A16
COLUMN privilege          FORMAT A26
COLUMN granted_role       FORMAT A20
COLUMN resource_name      FORMAT A26
COLUMN limit              FORMAT A12

SPOOL phase0_step07_create_accounts.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: right account, right container.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TIS_PDB_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TIS_PDB_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. Profile for SERVICE accounts (used by programs, not people).
--    Their passwords must not silently expire before the demo, but
--    repeated wrong passwords still lock the account for 1 hour.
-- ---------------------------------------------------------------------
CREATE PROFILE tis_service_profile LIMIT
  FAILED_LOGIN_ATTEMPTS  5
  PASSWORD_LOCK_TIME     1/24
  PASSWORD_LIFE_TIME     UNLIMITED
  INACTIVE_ACCOUNT_TIME  UNLIMITED;

-- ---------------------------------------------------------------------
-- 3. Roles: object privileges (SELECT on views, EXECUTE on packages)
--    will be granted to these roles later, never directly to users.
-- ---------------------------------------------------------------------
CREATE ROLE tis_app_role;
CREATE ROLE tis_ai_read_role;

-- ---------------------------------------------------------------------
-- 4. Passwords (asked twice, compared, never shown).
-- ---------------------------------------------------------------------
SET DEFINE ON
ACCEPT pw_admin   CHAR PROMPT 'Password for TACTICAL_ADMIN: '         HIDE
ACCEPT pw_admin2  CHAR PROMPT 'Confirm password for TACTICAL_ADMIN: ' HIDE
ACCEPT pw_app     CHAR PROMPT 'Password for TACTICAL_APP: '           HIDE
ACCEPT pw_app2    CHAR PROMPT 'Confirm password for TACTICAL_APP: '   HIDE
ACCEPT pw_ai      CHAR PROMPT 'Password for AI_READER: '              HIDE
ACCEPT pw_ai2     CHAR PROMPT 'Confirm password for AI_READER: '      HIDE

BEGIN
  IF '&pw_admin' IS NULL OR '&pw_admin' <> '&pw_admin2' THEN
    RAISE_APPLICATION_ERROR(-20902, 'TACTICAL_ADMIN passwords are empty or do not match.');
  END IF;
  IF '&pw_app' IS NULL OR '&pw_app' <> '&pw_app2' THEN
    RAISE_APPLICATION_ERROR(-20902, 'TACTICAL_APP passwords are empty or do not match.');
  END IF;
  IF '&pw_ai' IS NULL OR '&pw_ai' <> '&pw_ai2' THEN
    RAISE_APPLICATION_ERROR(-20902, 'AI_READER passwords are empty or do not match.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('All three passwords confirmed.');
END;
/

-- ---------------------------------------------------------------------
-- 5. TACTICAL_ADMIN: schema owner.
--    Privileges are granted DIRECTLY (not via a role) because PL/SQL
--    stored code ignores roles; the owner's packages must work.
-- ---------------------------------------------------------------------
CREATE USER tactical_admin IDENTIFIED BY "&pw_admin"
  DEFAULT TABLESPACE   tis_data
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON   tis_data;

GRANT CREATE SESSION,
      CREATE TABLE,
      CREATE VIEW,
      CREATE MATERIALIZED VIEW,
      CREATE SEQUENCE,
      CREATE PROCEDURE,
      CREATE TRIGGER,
      CREATE TYPE,
      CREATE SYNONYM,
      CREATE JOB
  TO tactical_admin;

-- ---------------------------------------------------------------------
-- 6. TACTICAL_APP: application backend. Can log in, owns nothing,
--    has NO storage quota (cannot create tables), gets object access
--    later only through TIS_APP_ROLE.
-- ---------------------------------------------------------------------
CREATE USER tactical_app IDENTIFIED BY "&pw_app"
  DEFAULT TABLESPACE   tis_data
  TEMPORARY TABLESPACE temp
  PROFILE              tis_service_profile;

GRANT CREATE SESSION TO tactical_app;
GRANT tis_app_role   TO tactical_app;

-- ---------------------------------------------------------------------
-- 7. AI_READER: read-only AI account. Can log in, owns nothing, no
--    quota; later only SELECT on V_AI_* views through TIS_AI_READ_ROLE.
-- ---------------------------------------------------------------------
CREATE USER ai_reader IDENTIFIED BY "&pw_ai"
  DEFAULT TABLESPACE   tis_data
  TEMPORARY TABLESPACE temp
  PROFILE              tis_service_profile;

GRANT CREATE SESSION   TO ai_reader;
GRANT tis_ai_read_role TO ai_reader;

-- Forget the passwords.
UNDEFINE pw_admin pw_admin2 pw_app pw_app2 pw_ai pw_ai2
SET DEFINE OFF

-- ---------------------------------------------------------------------
-- 8. Verify.
-- ---------------------------------------------------------------------
PROMPT === Accounts ===
SELECT username, account_status, profile, default_tablespace
FROM   dba_users
WHERE  username IN ('TIS_PDB_ADMIN', 'TACTICAL_ADMIN', 'TACTICAL_APP', 'AI_READER')
ORDER  BY username;

PROMPT === Storage quotas (only TACTICAL_ADMIN should appear; -1 = unlimited) ===
SELECT username, tablespace_name, max_bytes
FROM   dba_ts_quotas
WHERE  username IN ('TACTICAL_ADMIN', 'TACTICAL_APP', 'AI_READER');

PROMPT === System privileges ===
SELECT grantee, privilege
FROM   dba_sys_privs
WHERE  grantee IN ('TACTICAL_ADMIN', 'TACTICAL_APP', 'AI_READER')
ORDER  BY grantee, privilege;

PROMPT === Roles ===
SELECT grantee, granted_role
FROM   dba_role_privs
WHERE  grantee IN ('TACTICAL_ADMIN', 'TACTICAL_APP', 'AI_READER')
ORDER  BY grantee;

PROMPT === Service profile limits ===
SELECT resource_name, limit
FROM   dba_profiles
WHERE  profile = 'TIS_SERVICE_PROFILE'
AND    resource_name IN ('FAILED_LOGIN_ATTEMPTS', 'PASSWORD_LOCK_TIME',
                         'PASSWORD_LIFE_TIME', 'INACTIVE_ACCOUNT_TIME')
ORDER  BY resource_name;

SPOOL OFF
SET ECHO OFF
