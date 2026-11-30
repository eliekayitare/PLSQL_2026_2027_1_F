-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4b (part 3) : Fix the duplicate ranking, void run 22
--
-- What went wrong (found by comparing with an independent prediction):
--   V_FD_ALL_CHECKED ranked duplicate matches across ALL runs, including
--   the 27,171 leftover staging rows of FAILED run 21 (same files, same
--   lines as run 22). With two identical rows Oracle picked one at random,
--   so 13,749 real matches of run 22 were wrongly rejected as
--   DUPLICATE_MATCH. Predicted 264,964 loaded / 310 rejected; got
--   251,215 / 14,059. The balance check passed (no row was lost) - the
--   DECISIONS were wrong, which only the prediction could reveal.
--
-- This script:
--   1. adds MATCHES.etl_run_id (which load created each match - lineage)
--   2. recreates V_FD_ALL_CHECKED with duplicates ranked WITHIN one run
--   3. recompiles ETL_LOAD_PKG (void_run, purge_failed_staging, etl_run_id)
--   4. voids run 22: removes what it loaded, marks it FAILED with the reason
--   5. purges the staging rows of all FAILED runs (21, 22)
-- Then: re-stage with the Python loader and run 07 again.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/08_fix_duplicate_ranking_and_void_run.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN source        FORMAT A14
COLUMN status        FORMAT A8
COLUMN error_message FORMAT A90 WORD_WRAPPED

-- Guards run BEFORE the spool starts, so a second run can never overwrite
-- the evidence of the first one (that happened once on 2026-11-30).
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
  FOR c IN (SELECT 1 FROM user_tab_columns WHERE table_name = 'MATCHES' AND column_name = 'ETL_RUN_ID') LOOP
    RAISE_APPLICATION_ERROR(-20110,
      'This one-time fix was already applied (MATCHES.ETL_RUN_ID exists). Nothing was changed.');
  END LOOP;
END;
/

SPOOL docs/evidence/phase3/phase3_step04b3_fix_and_void_run22.txt

ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

PROMPT === Before ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected FROM etl_runs ORDER BY run_id;
SELECT (SELECT COUNT(*) FROM matches) AS matches,
       (SELECT COUNT(*) FROM rejected_records WHERE reason_code = 'DUPLICATE_MATCH') AS duplicate_rejects
FROM   dual;

PROMPT === 1. Lineage column: which ETL run created each match ===
ALTER TABLE matches ADD (etl_run_id NUMBER(8) CONSTRAINT fk_matches_etl_run REFERENCES etl_runs (run_id));
CREATE INDEX ix_matches_etl_run ON matches (etl_run_id);
COMMENT ON COLUMN matches.etl_run_id IS 'ETL run that loaded this match (lineage)';

-- every match in the table was loaded by run 22 - prove it before recording it
DECLARE
  v_loaded etl_runs.rows_loaded%TYPE;
BEGIN
  SELECT rows_loaded INTO v_loaded FROM etl_runs WHERE run_id = 22 AND status = 'SUCCESS';
  UPDATE matches SET etl_run_id = 22 WHERE etl_run_id IS NULL;
  IF SQL%ROWCOUNT <> v_loaded THEN
    RAISE_APPLICATION_ERROR(-20109, 'Expected ' || v_loaded || ' matches from run 22, found ' || SQL%ROWCOUNT);
  END IF;
  DBMS_OUTPUT.PUT_LINE(v_loaded || ' matches recorded as loaded by run 22');
END;
/

PROMPT === 2. Duplicates are ranked within ONE run ===
CREATE OR REPLACE VIEW v_fd_all_checked AS
SELECT u.*,
       CASE
         WHEN u.reject_reason IS NOT NULL THEN u.reject_reason
         -- ranked WITHIN one run: rows of other (e.g. failed) runs never compete
         WHEN ROW_NUMBER() OVER (
                PARTITION BY u.run_id,
                             CASE WHEN u.reject_reason IS NULL THEN u.competition_id END,
                             CASE WHEN u.reject_reason IS NULL THEN u.match_date END,
                             CASE WHEN u.reject_reason IS NULL THEN u.home_team_id END,
                             CASE WHEN u.reject_reason IS NULL THEN u.away_team_id END
                ORDER BY u.source_file, u.source_line) > 1 THEN 'DUPLICATE_MATCH'
         WHEN EXISTS (SELECT 1 FROM matches m
                      WHERE  m.competition_id = u.competition_id AND m.match_date = u.match_date
                      AND    m.home_team_id = u.home_team_id     AND m.away_team_id = u.away_team_id)
                                          THEN 'ALREADY_LOADED'
       END AS final_reason
FROM (SELECT * FROM v_fd_main_checked
      UNION ALL
      SELECT * FROM v_fd_extra_checked) u;

PROMPT === 3. Recompile ETL_LOAD_PKG ===
@@etl_load_pkg.sql
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('ETL_LOAD_PKG', 'V_FD_ALL_CHECKED', 'ETL_FD_WORK') ORDER BY object_name, object_type;

PROMPT === 4. Void run 22 and purge failed staging ===
BEGIN
  etl_load_pkg.void_run(22,
    'duplicate ranking spanned runs (leftover staging rows of failed run 21 competed with run 22): '
    || '13,749 real matches wrongly rejected as DUPLICATE_MATCH. Fixed in V_FD_ALL_CHECKED; data re-staged and reloaded.');
  etl_load_pkg.purge_failed_staging;
END;
/
COMMIT;

PROMPT === After ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected, error_message
FROM   etl_runs ORDER BY run_id;

SELECT (SELECT COUNT(*) FROM matches)          AS matches,
       (SELECT COUNT(*) FROM match_team_stats) AS team_stats,
       (SELECT COUNT(*) FROM match_odds)       AS odds,
       (SELECT COUNT(*) FROM rejected_records) AS rejects,
       (SELECT COUNT(*) FROM stg_fd_matches)   AS stg_fd,
       (SELECT COUNT(*) FROM stg_tm_games)     AS stg_tm_games
FROM   dual;

SPOOL OFF
PROMPT === Script finished. Next: python -m etl.load_staging --source football, then @sql/phase3/07_load_fd_matches.sql ===
