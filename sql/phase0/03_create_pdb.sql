-- =====================================================================
-- Tactical Intelligence System
-- Phase 0 / Task 0.3 : Create the project PDB from PDB$SEED
--
-- Run from the project folder:
--     sqlplus / as sysdba
--     SQL> @sql\phase0\03_create_pdb.sql
--
-- Output is spooled to phase0_step03_create_pdb.txt (no password in it).
-- =====================================================================

-- Stop immediately if any statement fails (no half-finished work).
WHENEVER SQLERROR EXIT SQL.SQLCODE

SET ECHO ON
SET DEFINE ON
SET VERIFY OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN name      FORMAT A32
COLUMN file_name FORMAT A100

SPOOL phase0_step03_create_pdb.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: PDBs can only be created from CDB$ROOT.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'CDB$ROOT' THEN
    RAISE_APPLICATION_ERROR(-20900, 'Must be connected to CDB$ROOT as SYSDBA.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. Make sure the target folder for the new PDB's datafiles exists.
-- ---------------------------------------------------------------------
HOST if not exist "C:\app\Elysee\product\21c\oradata\XE\TACTICAL_INTELLIGENCE_SYSTEM" mkdir "C:\app\Elysee\product\21c\oradata\XE\TACTICAL_INTELLIGENCE_SYSTEM"

-- ---------------------------------------------------------------------
-- 3. Ask for the PDB admin password (typing is hidden, never spooled).
-- ---------------------------------------------------------------------
ACCEPT tis_pdb_admin_pw CHAR PROMPT 'Enter a password for TIS_PDB_ADMIN: ' HIDE

-- ---------------------------------------------------------------------
-- 4. Create the PDB.
-- ---------------------------------------------------------------------
CREATE PLUGGABLE DATABASE TACTICAL_INTELLIGENCE_SYSTEM
  ADMIN USER tis_pdb_admin IDENTIFIED BY "&tis_pdb_admin_pw"
  DEFAULT TABLESPACE tis_data
    DATAFILE 'C:\APP\ELYSEE\PRODUCT\21C\ORADATA\XE\TACTICAL_INTELLIGENCE_SYSTEM\TIS_DATA01.DBF'
    SIZE 500M AUTOEXTEND ON NEXT 100M MAXSIZE 4G
  FILE_NAME_CONVERT = (
    'C:\APP\ELYSEE\PRODUCT\21C\ORADATA\XE\PDBSEED\',
    'C:\APP\ELYSEE\PRODUCT\21C\ORADATA\XE\TACTICAL_INTELLIGENCE_SYSTEM\'
  );

-- Forget the password from SQL*Plus memory.
UNDEFINE tis_pdb_admin_pw
SET DEFINE OFF

-- ---------------------------------------------------------------------
-- 5. Verify (a newly created PDB is MOUNTED, not yet open).
-- ---------------------------------------------------------------------
SHOW PDBS

SELECT name, open_mode, restricted
FROM   v$pdbs
WHERE  name = 'TACTICAL_INTELLIGENCE_SYSTEM';

SELECT d.name AS file_name, ROUND(d.bytes/1024/1024) AS mb
FROM   v$datafile d JOIN v$pdbs p ON p.con_id = d.con_id
WHERE  p.name = 'TACTICAL_INTELLIGENCE_SYSTEM'
ORDER  BY d.file#;

SELECT t.name AS file_name
FROM   v$tempfile t JOIN v$pdbs p ON p.con_id = t.con_id
WHERE  p.name = 'TACTICAL_INTELLIGENCE_SYSTEM';

SPOOL OFF
SET ECHO OFF
