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
-- 2. Package specification (the public contract)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE etl_control_pkg AUTHID DEFINER AS

  e_run_in_progress  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_run_in_progress, -20101);
  e_run_not_open     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_run_not_open,    -20102);
  e_unknown_source   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_source,  -20103);
  e_missing_argument EXCEPTION;  PRAGMA EXCEPTION_INIT(e_missing_argument, -20104);

  -- Opens a new run for p_source ('FOOTBALL_DATA' or 'TRANSFERMARKT').
  FUNCTION start_run(p_source       IN VARCHAR2,
                     p_triggered_by IN VARCHAR2) RETURN NUMBER;

  -- Records one raw file read by a RUNNING run.
  PROCEDURE register_file(p_run_id    IN NUMBER,
                          p_file_name IN VARCHAR2,
                          p_sha256    IN VARCHAR2,
                          p_bytes     IN NUMBER,
                          p_rows_read IN NUMBER);

  -- Closes a RUNNING run as FAILED, keeping the error message.
  PROCEDURE fail_run(p_run_id IN NUMBER,
                     p_error  IN VARCHAR2);

  -- 'RUNNING', 'SUCCESS', 'FAILED', or NULL if the run does not exist.
  FUNCTION run_status(p_run_id IN NUMBER) RETURN VARCHAR2;

END etl_control_pkg;
/

-- ---------------------------------------------------------------------
-- 3. Package body (the implementation)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY etl_control_pkg AS

  -- raises ORA-20102 unless the run exists and is RUNNING; locks the row
  -- so two sessions cannot change the same run at the same time
  PROCEDURE assert_running(p_run_id IN NUMBER) IS
    v_status etl_runs.status%TYPE;
  BEGIN
    SELECT status INTO v_status
    FROM   etl_runs
    WHERE  run_id = p_run_id
    FOR UPDATE;

    IF v_status <> 'RUNNING' THEN
      RAISE_APPLICATION_ERROR(-20102,
        'ETL run ' || p_run_id || ' is ' || v_status || ', not RUNNING.');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20102, 'ETL run ' || p_run_id || ' does not exist.');
  END assert_running;

  FUNCTION start_run(p_source       IN VARCHAR2,
                     p_triggered_by IN VARCHAR2) RETURN NUMBER IS
    -- wider than etl_runs.source on purpose: a long wrong value must reach
    -- the ORA-20103 check instead of failing with a size error here
    v_source  VARCHAR2(200) := UPPER(TRIM(SUBSTR(p_source, 1, 200)));
    v_running NUMBER;
    v_run_id  etl_runs.run_id%TYPE;
  BEGIN
    IF v_source IS NULL OR TRIM(p_triggered_by) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20104, 'start_run needs a source and who triggered the run.');
    END IF;
    IF v_source NOT IN ('FOOTBALL_DATA', 'TRANSFERMARKT') THEN
      RAISE_APPLICATION_ERROR(-20103,
        'Unknown source "' || p_source || '". Use FOOTBALL_DATA or TRANSFERMARKT.');
    END IF;

    SELECT COUNT(*) INTO v_running
    FROM   etl_runs
    WHERE  source = v_source AND status = 'RUNNING';
    IF v_running > 0 THEN
      RAISE_APPLICATION_ERROR(-20101,
        'A ' || v_source || ' run is already RUNNING. Finish or fail it first.');
    END IF;

    INSERT INTO etl_runs (source, status, triggered_by)
    VALUES (v_source, 'RUNNING', SUBSTR(TRIM(p_triggered_by), 1, 30))
    RETURNING run_id INTO v_run_id;

    RETURN v_run_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN   -- the unique index caught a simultaneous start
      RAISE_APPLICATION_ERROR(-20101,
        'A ' || v_source || ' run is already RUNNING. Finish or fail it first.');
  END start_run;

  PROCEDURE register_file(p_run_id    IN NUMBER,
                          p_file_name IN VARCHAR2,
                          p_sha256    IN VARCHAR2,
                          p_bytes     IN NUMBER,
                          p_rows_read IN NUMBER) IS
  BEGIN
    IF p_run_id IS NULL OR p_file_name IS NULL OR p_sha256 IS NULL THEN
      RAISE_APPLICATION_ERROR(-20104, 'register_file needs a run id, a file name and a SHA-256.');
    END IF;
    assert_running(p_run_id);

    -- the table's constraints check the SHA-256 format and the counts
    INSERT INTO etl_run_files (run_id, file_name, sha256, file_bytes, rows_read)
    VALUES (p_run_id, p_file_name, LOWER(p_sha256), p_bytes, NVL(p_rows_read, 0));
  END register_file;

  PROCEDURE fail_run(p_run_id IN NUMBER,
                     p_error  IN VARCHAR2) IS
  BEGIN
    assert_running(p_run_id);
    UPDATE etl_runs
    SET    status        = 'FAILED',
           finished_at   = SYSTIMESTAMP,
           rows_read     = (SELECT NVL(SUM(rows_read), 0) FROM etl_run_files WHERE run_id = p_run_id),
           error_message = SUBSTR(NVL(TRIM(p_error), 'No error message given'), 1, 4000)
    WHERE  run_id = p_run_id;
  END fail_run;

  FUNCTION run_status(p_run_id IN NUMBER) RETURN VARCHAR2 IS
    v_status etl_runs.status%TYPE;
  BEGIN
    SELECT status INTO v_status FROM etl_runs WHERE run_id = p_run_id;
    RETURN v_status;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END run_status;

END etl_control_pkg;
/

SHOW ERRORS PACKAGE etl_control_pkg
SHOW ERRORS PACKAGE BODY etl_control_pkg

-- ---------------------------------------------------------------------
-- 4. The loader may EXECUTE the package - and still has no privilege on
--    ETL_RUNS / ETL_RUN_FILES themselves.
-- ---------------------------------------------------------------------
GRANT EXECUTE ON etl_control_pkg TO tis_app_role;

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
