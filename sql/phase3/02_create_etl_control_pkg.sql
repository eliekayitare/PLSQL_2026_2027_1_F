-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.2 : ETL_CONTROL_PKG - the life cycle of a data load
--
--   start_run      open a run (status RUNNING), return its run_id
--   register_file  record a raw file read by the run (name, SHA-256, rows)
--   fail_run       close a run as FAILED with the error message
--   run_status     status of a run (the loader cannot read ETL_RUNS itself)
--
-- TACTICAL_APP gets EXECUTE on this package only. The package runs with
-- the OWNER's rights (definer rights), so the loader can record its runs
-- through these controlled entry points without any privilege on
-- ETL_RUNS / ETL_RUN_FILES themselves.
--
-- Error codes (ETL range ORA-201xx):
--   ORA-20101  a run for this source is already RUNNING
--   ORA-20102  run does not exist or is not RUNNING
--   ORA-20103  unknown source
--   ORA-20104  required argument missing
--
-- The package never COMMITs: the caller decides (the loader commits
-- after a file is fully staged, the tests roll back).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/02_create_etl_control_pkg.sql
-- Then (PowerShell, venv active):  python -m tests.test_etl_control
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A13
COLUMN grantee     FORMAT A14
COLUMN privilege   FORMAT A10
COLUMN table_name  FORMAT A22
COLUMN index_name  FORMAT A26
COLUMN column_expression FORMAT A50

SPOOL docs/evidence/phase3/phase3_step02_etl_control_pkg.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 1. Database guarantee: at most ONE running load per source.
--    (The package also checks this, but only an index is safe when two
--     loaders start at exactly the same moment.)
-- ---------------------------------------------------------------------
CREATE UNIQUE INDEX ux_etl_runs_one_running ON etl_runs (
  CASE WHEN status = 'RUNNING' THEN source END);

-- ---------------------------------------------------------------------
-- 2-4. Package specification, body and EXECUTE grant (separate file so
--      later phases can recompile it)
-- ---------------------------------------------------------------------
@@etl_control_pkg.sql

-- ---------------------------------------------------------------------
-- 5. Verification
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'ETL_CONTROL_PKG'
ORDER  BY object_type;

SELECT table_name, grantee, privilege
FROM   user_tab_privs_made
WHERE  table_name IN ('ETL_CONTROL_PKG', 'ETL_RUNS', 'ETL_RUN_FILES');

SELECT i.table_name, i.index_name, e.column_expression
FROM   user_indexes i
JOIN   user_ind_expressions e ON e.index_name = i.index_name
WHERE  i.index_name = 'UX_ETL_RUNS_ONE_RUNNING';

SPOOL OFF
PROMPT === Script finished. Now run (PowerShell, venv active): python -m tests.test_etl_control ===
