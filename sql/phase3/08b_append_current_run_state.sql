-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4b : append the CURRENT run state to the reconstructed
-- evidence file of script 08 (read-only: SELECT statements only).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/08b_append_current_run_state.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN source        FORMAT A14
COLUMN status        FORMAT A8
COLUMN error_message FORMAT A90 WORD_WRAPPED

SPOOL docs/evidence/phase3/phase3_step04b3_fix_and_void_run22.txt APPEND

PROMPT
PROMPT B. Current state, queried from the database
PROMPT ============================================
SELECT TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') AS queried_at, USER AS queried_by FROM dual;

SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected, error_message
FROM   etl_runs ORDER BY run_id;

SELECT etl_run_id, COUNT(*) AS matches FROM matches GROUP BY etl_run_id ORDER BY etl_run_id;

SELECT (SELECT COUNT(*) FROM matches)                                   AS matches,
       (SELECT COUNT(*) FROM rejected_records)                          AS rejects,
       (SELECT COUNT(*) FROM rejected_records WHERE run_id = 22)        AS rejects_of_run_22,
       (SELECT COUNT(*) FROM stg_fd_matches WHERE run_id IN (21, 22))   AS staging_of_failed_runs
FROM   dual;

SPOOL OFF
