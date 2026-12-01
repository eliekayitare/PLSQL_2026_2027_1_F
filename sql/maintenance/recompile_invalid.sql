-- =====================================================================
-- Tactical Intelligence System
-- Maintenance: recompile every INVALID object of the TACTICAL_ADMIN schema
--
-- Oracle marks dependent objects INVALID when something they depend on
-- changes (dependency tracking); they would recompile on next use, but a
-- healthy schema shows zero invalid objects. Safe to run at any time.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/maintenance/recompile_invalid.sql
-- Evidence: docs/evidence/maintenance/recompile_invalid.txt (appended)
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A30
COLUMN object_type FORMAT A14
COLUMN status      FORMAT A8
COLUMN text        FORMAT A100 WORD_WRAPPED

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/maintenance/recompile_invalid.txt APPEND

PROMPT
PROMPT ==== Recompile invalid objects ====
SELECT TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') AS run_at, USER AS run_by FROM dual;

PROMPT --- before
SELECT object_name, object_type, status FROM user_objects WHERE status <> 'VALID' ORDER BY object_type, object_name;

-- compile_all => FALSE: only the INVALID objects, in dependency order
EXEC DBMS_UTILITY.COMPILE_SCHEMA(schema => USER, compile_all => FALSE)

PROMPT --- after (expected: no rows selected)
SELECT object_name, object_type, status FROM user_objects WHERE status <> 'VALID' ORDER BY object_type, object_name;

PROMPT --- compilation errors, if any (expected: no rows selected)
SELECT name AS object_name, type AS object_type, line, text FROM user_errors ORDER BY name, type, sequence;

SPOOL OFF
