-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4b (part 1) : Validation layer for football-data rows
--
-- Creates (from the shared source file fd_validation_objects.sql):
--   ETL_UTIL_PKG, V_FD_MAIN_CHECKED, V_FD_EXTRA_CHECKED, V_FD_ALL_CHECKED
-- and the work table:
--   ETL_FD_WORK  global temporary table: the checked rows are computed
--                ONCE per load and reused by every insert
--
-- The validation rules are documented at the top of fd_validation_objects.sql.
-- (History: first version 2026-11-30 16:33; rules revised by script 11 the
--  same day so that bad statistics/odds no longer discard a real result.)
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/06_create_fd_validation.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A22
COLUMN object_type FORMAT A13
COLUMN check_name  FORMAT A40
COLUMN result      FORMAT A20

SPOOL docs/evidence/phase3/phase3_step04b1_fd_validation.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- Decimal point is '.', whatever the client's language settings are
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

@@fd_validation_objects.sql

-- Work table: the checked rows of ONE load, computed once.
-- ON COMMIT DELETE ROWS: emptied automatically when the load commits.
CREATE GLOBAL TEMPORARY TABLE etl_fd_work
ON COMMIT DELETE ROWS
AS SELECT * FROM v_fd_all_checked WHERE 1 = 0;

COMMENT ON TABLE etl_fd_work IS 'Session work area for ETL_LOAD_PKG.load_fd_matches (rows vanish at commit)';

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('ETL_UTIL_PKG', 'V_FD_MAIN_CHECKED', 'V_FD_EXTRA_CHECKED',
                       'V_FD_ALL_CHECKED', 'ETL_FD_WORK')
ORDER  BY object_name, object_type;

SELECT 'to_num(''3.576470588'')'  AS check_name, TO_CHAR(etl_util_pkg.to_num('3.576470588')) AS result FROM dual UNION ALL
SELECT 'to_num(''#REF!'')',         NVL(TO_CHAR(etl_util_pkg.to_num('#REF!')), 'NULL')     FROM dual UNION ALL
SELECT 'to_num(''NA'')',            NVL(TO_CHAR(etl_util_pkg.to_num('NA')), 'NULL')        FROM dual UNION ALL
SELECT 'is_count(''12'')',          TO_CHAR(etl_util_pkg.is_count('12'))                   FROM dual UNION ALL
SELECT 'is_count(''-1'')',          TO_CHAR(etl_util_pkg.is_count('-1'))                   FROM dual UNION ALL
SELECT 'is_count(''2.5'')',         TO_CHAR(etl_util_pkg.is_count('2.5'))                  FROM dual UNION ALL
SELECT 'is_count(''NA'')',          TO_CHAR(etl_util_pkg.is_count('NA'))                   FROM dual UNION ALL
SELECT 'is_odds(''1'')',            TO_CHAR(etl_util_pkg.is_odds('1'))                     FROM dual UNION ALL
SELECT 'is_odds(''1.01'')',         TO_CHAR(etl_util_pkg.is_odds('1.01'))                  FROM dual UNION ALL
SELECT 'result_of(2, 1)',           etl_util_pkg.result_of(2, 1)                           FROM dual;

SPOOL OFF
PROMPT === Script finished ===
