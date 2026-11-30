-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4c (part 3) : Revise the validation rule, void run 41
--
-- Found while linking Transfermarkt (script 10): 5,319 of 5,320 games
-- linked. The missing game, Newcastle 2-4 West Ham (15/08/2021), is a
-- real result BOTH sources agree on; football-data.co.uk lists West Ham
-- with 9 shots on target from 8 shots, and the rule "a row is loaded only
-- if every value is valid" discarded the whole MATCH for a SHOTS typo.
-- Same for 31 more real results (20 shot inconsistencies, 10 Bet365 odds,
-- 1 'NA' attendance).
--
-- Revised rule (see fd_validation_objects.sql):
--   * the MATCH (date, teams, score, result) decides whether a row loads
--   * bad statistics / one bookmaker's bad odds reject only THAT PART,
--     logged in REJECTED_RECORDS with target_table MATCH_TEAM_STATS /
--     MATCH_ODDS (Rule 3: every bad value is still rejected and logged)
--   * 'NA' / 'N/A' (not available) counts as an empty value
-- Independent prediction: 265,274 read = 264,996 loaded + 278 rejected,
-- plus 31 rejected parts (20 statistics, 11 odds).
--
-- This script: installs the revised rules, rebuilds the work table,
-- recompiles ETL_LOAD_PKG, voids run 41 and purges failed staging.
-- Then: re-stage (Python loader), reload (07), relink (10).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/11_revise_fd_rules_and_void_run.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN source        FORMAT A14
COLUMN status        FORMAT A8
COLUMN error_message FORMAT A90 WORD_WRAPPED
COLUMN object_name   FORMAT A22
COLUMN object_type   FORMAT A13

-- Guards BEFORE the spool: a second run changes nothing and keeps the evidence
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
  FOR c IN (SELECT 1 FROM user_tab_columns WHERE table_name = 'ETL_FD_WORK' AND column_name = 'STATS_ISSUE') LOOP
    RAISE_APPLICATION_ERROR(-20110,
      'This one-time fix was already applied (ETL_FD_WORK.STATS_ISSUE exists). Nothing was changed.');
  END LOOP;
END;
/

SPOOL docs/evidence/phase3/phase3_step04c3_revise_rules_void_run41.txt

ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

PROMPT === Before ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected FROM etl_runs ORDER BY run_id;
SELECT reason_code, COUNT(*) AS rows_rejected FROM rejected_records GROUP BY reason_code ORDER BY 2 DESC;

PROMPT === 1. Revised validation rules ===
@@fd_validation_objects.sql

PROMPT === 2. Rebuild the work table (it has new columns) ===
DROP TABLE etl_fd_work;
CREATE GLOBAL TEMPORARY TABLE etl_fd_work
ON COMMIT DELETE ROWS
AS SELECT * FROM v_fd_all_checked WHERE 1 = 0;
COMMENT ON TABLE etl_fd_work IS 'Session work area for ETL_LOAD_PKG.load_fd_matches (rows vanish at commit)';

PROMPT === 3. Recompile ETL_LOAD_PKG ===
@@etl_load_pkg.sql
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('ETL_UTIL_PKG', 'ETL_LOAD_PKG', 'V_FD_MAIN_CHECKED', 'V_FD_EXTRA_CHECKED',
                       'V_FD_ALL_CHECKED', 'ETL_FD_WORK', 'V_TM_GAMES_TYPED')
ORDER  BY object_name, object_type;

PROMPT === 4. Void run 41 and purge failed staging ===
BEGIN
  etl_load_pkg.void_run(41,
    'validation rule revised: invalid statistics/odds discarded 32 real match results '
    || '(e.g. Newcastle 2-4 West Ham 15/08/2021, AST 9 > AS 8). Now only that part is rejected; '
    || 'data re-staged and reloaded.');
  etl_load_pkg.purge_failed_staging;
END;
/
COMMIT;

PROMPT === After ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected, error_message
FROM   etl_runs ORDER BY run_id;

SELECT (SELECT COUNT(*) FROM matches)                              AS matches,
       (SELECT COUNT(*) FROM rejected_records)                     AS rejects,
       (SELECT COUNT(*) FROM teams WHERE tm_club_id IS NOT NULL)   AS teams_with_tm_id,
       (SELECT COUNT(*) FROM stg_fd_matches)                       AS stg_fd,
       (SELECT COUNT(*) FROM stg_tm_games)                         AS stg_tm_games
FROM   dual;

SPOOL OFF
PROMPT === Next: python -m etl.load_staging --source football, then @sql/phase3/07_load_fd_matches.sql, then @sql/phase3/10_link_transfermarkt.sql ===
