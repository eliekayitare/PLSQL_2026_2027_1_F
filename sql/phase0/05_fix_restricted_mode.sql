-- =====================================================================
-- Tactical Intelligence System
-- Phase 0 / Task 0.3 D (fix) : Clear RESTRICTED mode on the PDB
--
-- Cause found in pdb_plug_in_violations:
--   "Sync PDB failed with ORA-959 during
--    'ALTER USER c##elysee QUOTA UNLIMITED ON USERS'"
-- The common user C##ELYSEE was given a quota on tablespace USERS in the
-- root. Oracle replays that statement in every PDB, but PDB$SEED (and
-- therefore our new PDB) has no USERS tablespace -> ORA-00959 -> the PDB
-- opens RESTRICTED.
--
-- Fix: create a small USERS tablespace in our PDB, re-run the sync,
--      then close/open the PDB so it comes up unrestricted.
--
-- Run from the project folder:
--     sqlplus / as sysdba
--     SQL> @sql\phase0\05_fix_restricted_mode.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN name            FORMAT A32
COLUMN tablespace_name FORMAT A15
COLUMN file_name       FORMAT A90
COLUMN message         FORMAT A80
COLUMN type            FORMAT A8
COLUMN status          FORMAT A10
COLUMN con_name        FORMAT A32
COLUMN username        FORMAT A15
COLUMN privilege       FORMAT A25
COLUMN granted_role    FORMAT A20

SPOOL phase0_step05_fix_restricted.txt

-- 1. Safety check: must start in CDB$ROOT.
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'CDB$ROOT' THEN
    RAISE_APPLICATION_ERROR(-20900, 'Must be connected to CDB$ROOT as SYSDBA.');
  END IF;
END;
/

-- 2. Move into our PDB.
ALTER SESSION SET CONTAINER = TACTICAL_INTELLIGENCE_SYSTEM;
SHOW CON_NAME
-- DBMS_OUTPUT must be re-enabled after switching container.
SET SERVEROUTPUT ON

-- 3. Create the missing USERS tablespace (only if it does not exist).
DECLARE
  v_count PLS_INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM dba_tablespaces WHERE tablespace_name = 'USERS';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE q'[CREATE TABLESPACE users
      DATAFILE 'C:\APP\ELYSEE\PRODUCT\21C\ORADATA\XE\TACTICAL_INTELLIGENCE_SYSTEM\USERS01.DBF'
      SIZE 10M AUTOEXTEND ON NEXT 10M MAXSIZE 100M]';
    DBMS_OUTPUT.PUT_LINE('USERS tablespace created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('USERS tablespace already exists -> nothing to do.');
  END IF;
END;
/

-- 4. Replay the pending common-user statements from the root.
EXEC DBMS_PDB.SYNC_PDB;
-- SYNC_PDB leaves its work uncommitted; an open transaction would block
-- CLOSE with ORA-65023, so end it here inside the PDB.
COMMIT;

-- 5. Back to the root, restart ONLY our PDB, save its state again.
ALTER SESSION SET CONTAINER = CDB$ROOT;
ALTER PLUGGABLE DATABASE TACTICAL_INTELLIGENCE_SYSTEM CLOSE IMMEDIATE;
ALTER PLUGGABLE DATABASE TACTICAL_INTELLIGENCE_SYSTEM OPEN READ WRITE;
ALTER PLUGGABLE DATABASE TACTICAL_INTELLIGENCE_SYSTEM SAVE STATE;

-- 6. Verify.
SHOW PDBS

SELECT name, open_mode, restricted
FROM   v$pdbs
WHERE  name = 'TACTICAL_INTELLIGENCE_SYSTEM';

SELECT con_name, state
FROM   dba_pdb_saved_states
WHERE  con_name = 'TACTICAL_INTELLIGENCE_SYSTEM';

PROMPT === All violations for our PDB (expect the ORA-959 one to be RESOLVED) ===
SELECT type, status, message
FROM   pdb_plug_in_violations
WHERE  name = 'TACTICAL_INTELLIGENCE_SYSTEM';

-- 7. Inside the PDB: confirm tablespaces and see what C##ELYSEE can do here.
ALTER SESSION SET CONTAINER = TACTICAL_INTELLIGENCE_SYSTEM;

SELECT tablespace_name, file_name, ROUND(bytes/1024/1024) AS mb
FROM   dba_data_files
ORDER  BY tablespace_name;

PROMPT === Common user C##ELYSEE as seen inside our PDB ===
SELECT username, account_status, common FROM dba_users WHERE username = 'C##ELYSEE';
SELECT privilege    FROM dba_sys_privs  WHERE grantee = 'C##ELYSEE';
SELECT granted_role FROM dba_role_privs WHERE grantee = 'C##ELYSEE';

ALTER SESSION SET CONTAINER = CDB$ROOT;
SHOW CON_NAME

SPOOL OFF
SET ECHO OFF
