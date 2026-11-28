-- =====================================================================
-- Tactical Intelligence System
-- Phase 0 / Task 0.4 : Open the PDB, save its state, verify, and
--                      replace the PDB admin password.
--
-- Run from the project folder:
--     sqlplus / as sysdba
--     SQL> @sql\phase0\04_open_pdb.sql
--
-- Output is spooled to phase0_step04_open_pdb.txt (no password in it).
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE

SET ECHO ON
SET DEFINE OFF
SET VERIFY OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN name                FORMAT A32
COLUMN con_name            FORMAT A32
COLUMN file_name           FORMAT A90
COLUMN tablespace_name     FORMAT A15
COLUMN username            FORMAT A15
COLUMN account_status      FORMAT A15
COLUMN default_tablespace  FORMAT A18
COLUMN granted_role        FORMAT A15
COLUMN property_value      FORMAT A20
COLUMN network_name        FORMAT A32
COLUMN message             FORMAT A80
COLUMN type                FORMAT A8
COLUMN status              FORMAT A10

SPOOL phase0_step04_open_pdb.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: must start in CDB$ROOT.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'CDB$ROOT' THEN
    RAISE_APPLICATION_ERROR(-20900, 'Must be connected to CDB$ROOT as SYSDBA.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. Open the PDB for normal use (only if still closed), then remember
--    that state. Idempotent: safe to run more than once.
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  v_mode v$pdbs.open_mode%TYPE;
BEGIN
  SELECT open_mode INTO v_mode
  FROM   v$pdbs
  WHERE  name = 'TACTICAL_INTELLIGENCE_SYSTEM';

  IF v_mode = 'MOUNTED' THEN
    EXECUTE IMMEDIATE 'ALTER PLUGGABLE DATABASE TACTICAL_INTELLIGENCE_SYSTEM OPEN READ WRITE';
    DBMS_OUTPUT.PUT_LINE('PDB was MOUNTED -> opened READ WRITE.');
  ELSIF v_mode = 'READ WRITE' THEN
    DBMS_OUTPUT.PUT_LINE('PDB already open READ WRITE -> nothing to do.');
  ELSE
    RAISE_APPLICATION_ERROR(-20901,
      'PDB is in unexpected mode ' || v_mode || '. Stop and investigate.');
  END IF;
END;
/

ALTER PLUGGABLE DATABASE TACTICAL_INTELLIGENCE_SYSTEM SAVE STATE;

-- ---------------------------------------------------------------------
-- 3. Verify from the root.
-- ---------------------------------------------------------------------
SHOW PDBS

SELECT name, open_mode, restricted
FROM   v$pdbs
WHERE  name = 'TACTICAL_INTELLIGENCE_SYSTEM';

SELECT con_name, state
FROM   dba_pdb_saved_states
WHERE  con_name = 'TACTICAL_INTELLIGENCE_SYSTEM';

-- Unresolved plug-in violations are the usual reason a PDB opens RESTRICTED.
SELECT type, status, message
FROM   pdb_plug_in_violations
WHERE  name = 'TACTICAL_INTELLIGENCE_SYSTEM'
AND    status <> 'RESOLVED';

SELECT name, network_name
FROM   v$services
WHERE  UPPER(name) = 'TACTICAL_INTELLIGENCE_SYSTEM';

-- ---------------------------------------------------------------------
-- 4. Switch into the new PDB and look inside.
-- ---------------------------------------------------------------------
ALTER SESSION SET CONTAINER = TACTICAL_INTELLIGENCE_SYSTEM;
SHOW CON_NAME

SELECT tablespace_name, file_name, ROUND(bytes/1024/1024) AS mb, autoextensible
FROM   dba_data_files
ORDER  BY tablespace_name;

SELECT property_value
FROM   database_properties
WHERE  property_name = 'DEFAULT_PERMANENT_TABLESPACE';

SELECT username, account_status, default_tablespace
FROM   dba_users
WHERE  username = 'TIS_PDB_ADMIN';

SELECT granted_role
FROM   dba_role_privs
WHERE  grantee = 'TIS_PDB_ADMIN';

-- ---------------------------------------------------------------------
-- 5. Replace the PDB admin password (typing hidden, never spooled).
-- ---------------------------------------------------------------------
SET DEFINE ON
ACCEPT tis_pdb_admin_pw CHAR PROMPT 'Enter a NEW password for TIS_PDB_ADMIN: ' HIDE
ALTER USER tis_pdb_admin IDENTIFIED BY "&tis_pdb_admin_pw";
UNDEFINE tis_pdb_admin_pw
SET DEFINE OFF

-- ---------------------------------------------------------------------
-- 6. Return to the root.
-- ---------------------------------------------------------------------
ALTER SESSION SET CONTAINER = CDB$ROOT;
SHOW CON_NAME

SPOOL OFF
SET ECHO OFF
