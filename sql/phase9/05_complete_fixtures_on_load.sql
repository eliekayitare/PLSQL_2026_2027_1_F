-- =====================================================================
-- Tactical Intelligence System
-- Phase 9 / Task 9.3c : results COMPLETE scheduled fixtures
--
-- Until now, a results row whose match was already in MATCHES was
-- rejected as ALREADY_LOADED. Since Phase 9 a match can be in MATCHES as
-- a SCHEDULED fixture (with predictions linked to it). Its result must
-- then complete that same row - not be rejected, not create a second one:
--   V_FD_ALL_CHECKED   ALREADY_LOADED only for a PLAYED match
--   ETL_LOAD_PKG       load_fd_matches step 3a: SCHEDULED -> PLAYED
--                      (score, result, status in one UPDATE, so the
--                      Phase 6 triggers serve suspensions and raise
--                      losing-streak alerts); odds are merged
--
-- Re-runnable. Run AS TACTICAL_ADMIN, from the project folder, with no
-- FOOTBALL_DATA run RUNNING:
--     SQL> @sql/phase9/05_complete_fixtures_on_load.sql
--     SQL> @sql/tests/test_complete_fixtures.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A22
COLUMN object_type FORMAT A13

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase9/phase9_step05_complete_fixtures.txt

PROMPT === 1. Validation rules (ALREADY_LOADED = already PLAYED) ===
@sql/phase3/fd_validation_objects.sql

PROMPT === 2. ETL_LOAD_PKG (load_fd_matches completes SCHEDULED fixtures) ===
@sql/phase3/etl_load_pkg.sql

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('ETL_UTIL_PKG', 'ETL_LOAD_PKG', 'V_FD_ALL_CHECKED', 'ETL_FD_WORK')
ORDER  BY object_name, object_type;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_complete_fixtures.sql ===
