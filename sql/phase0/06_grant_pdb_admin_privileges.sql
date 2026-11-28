-- =====================================================================
-- Tactical Intelligence System
-- Phase 0 / Step 0.4 (part 1) : Give TIS_PDB_ADMIN a focused set of
--                               account-management privileges.
--
-- Why: the PDB_DBA role that CREATE PLUGGABLE DATABASE gave to
-- TIS_PDB_ADMIN only contains CREATE SESSION and CREATE PLUGGABLE
-- DATABASE (verified 2026-11-28). It cannot create users yet.
--
-- Least privilege: instead of DBA or GRANT ANY PRIVILEGE, we grant only
--   * user / role / profile management, and
--   * the exact object-creation privileges the project schema will need,
--     WITH ADMIN OPTION so TIS_PDB_ADMIN may pass them on.
--
-- Run from the project folder (as SYSDBA, this is the LAST SYS step):
--     sqlplus / as sysdba
--     SQL> @sql\phase0\06_grant_pdb_admin_privileges.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE

SET ECHO ON
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN privilege    FORMAT A30
COLUMN admin_option FORMAT A12
COLUMN granted_role FORMAT A25

SPOOL phase0_step06_grant_pdb_admin.txt

-- 1. Move into our PDB (grants must be made INSIDE the PDB).
ALTER SESSION SET CONTAINER = TACTICAL_INTELLIGENCE_SYSTEM;
SHOW CON_NAME

-- 2. Account management (users, roles, profiles).
GRANT CREATE USER, ALTER USER, DROP USER      TO tis_pdb_admin;
GRANT CREATE ROLE                             TO tis_pdb_admin;
GRANT CREATE PROFILE, ALTER PROFILE, DROP PROFILE TO tis_pdb_admin;

-- 3. Privileges it may hand on to project accounts (WITH ADMIN OPTION).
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
  TO tis_pdb_admin WITH ADMIN OPTION;

-- 4. Read-only access to the data dictionary (to verify its own work).
GRANT SELECT_CATALOG_ROLE TO tis_pdb_admin;

-- 5. Verify.
SELECT privilege, admin_option
FROM   dba_sys_privs
WHERE  grantee = 'TIS_PDB_ADMIN'
ORDER  BY privilege;

SELECT granted_role
FROM   dba_role_privs
WHERE  grantee = 'TIS_PDB_ADMIN'
ORDER  BY granted_role;

ALTER SESSION SET CONTAINER = CDB$ROOT;
SHOW CON_NAME

SPOOL OFF
SET ECHO OFF
