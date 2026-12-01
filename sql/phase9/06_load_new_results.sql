-- =====================================================================
-- Tactical Intelligence System
-- Phase 9 / Task 9.3c : load new results (incremental FOOTBALL_DATA run)
--
-- Before (PowerShell, venv active):
--     python -m etl.download_sources --source football --first 2627 --last 2627 --force
--     python -m etl.load_staging --source football --since auto
-- Then AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase9/06_load_new_results.sql
-- Evidence: docs/evidence/phase9/phase9_step06_load_new_results.txt (APPENDED per load)
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN source        FORMAT A13
COLUMN target_table  FORMAT A16
COLUMN reason_code   FORMAT A20
COLUMN reason_text   FORMAT A60
COLUMN competition   FORMAT A16
COLUMN home_team     FORMAT A15
COLUMN away_team     FORMAT A15
COLUMN score         FORMAT A5
COLUMN model         FORMAT A12
COLUMN market        FORMAT A12

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase9/phase9_step06_load_new_results.txt APPEND

PROMPT
PROMPT ==== Load new results ====
SELECT TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') AS run_at,
       (SELECT COUNT(*) FROM matches WHERE match_status = 'SCHEDULED') AS scheduled_before
FROM   dual;

PROMPT === 1. Reference data, then results (one transaction: all or nothing) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'RUNNING';
  DBMS_OUTPUT.PUT_LINE('FOOTBALL_DATA run ' || v_run);
  etl_load_pkg.load_reference_data(v_run);
  etl_load_pkg.load_fd_matches(v_run);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20105, 'No RUNNING FOOTBALL_DATA run: stage the new results first '
                                    || '(python -m etl.load_staging --source football --since auto).');
END;
/
COMMIT;

PROMPT === 2. The run is closed and balanced ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected,
       rows_read - rows_loaded - rows_rejected AS missing
FROM   etl_runs WHERE run_id = (SELECT MAX(run_id) FROM etl_runs WHERE source = 'FOOTBALL_DATA');

PROMPT === 3. Why rows of this run were rejected ===
SELECT target_table, reason_code, COUNT(*) AS rejected, MIN(reason_text) AS reason_text
FROM   rejected_records
WHERE  run_id = (SELECT MAX(run_id) FROM etl_runs WHERE source = 'FOOTBALL_DATA')
GROUP  BY target_table, reason_code ORDER BY 1, 3 DESC;

PROMPT === 4. Fixtures completed by this run / still scheduled ===
SELECT (SELECT COUNT(*) FROM matches m
        WHERE  m.etl_run_id = (SELECT MAX(run_id) FROM etl_runs WHERE source = 'FOOTBALL_DATA')
        AND    EXISTS (SELECT 1 FROM match_predictions p WHERE p.match_id = m.match_id)) AS predicted_now_played,
       (SELECT COUNT(*) FROM matches WHERE match_status = 'SCHEDULED')                 AS still_scheduled,
       (SELECT TO_CHAR(MAX(match_date), 'YYYY-MM-DD') FROM matches WHERE match_status = 'PLAYED') AS latest_result
FROM   dual;

PROMPT === 5. Premier League: our prediction, the market's, and what happened ===
SELECT TO_CHAR(match_date, 'MM-DD') AS day, home_team, away_team,
       home_goals || '-' || away_goals AS score, result AS res,
       predicted_result || ' ' || TO_CHAR(100 * GREATEST(prob_home_win, prob_draw, prob_away_win), 'FM90') || '%' AS model,
       market_pick || ' ' || TO_CHAR(100 * GREATEST(market_home, market_draw, market_away), 'FM90') || '%' AS market,
       ROUND(exp_total_goals, 1) AS exp_goals, ROUND(exp_total_cards, 1) AS exp_cards, actual_cards AS cards
FROM   v_match_predictions
WHERE  country = 'England' AND competition_name = 'Premier League' AND result IS NOT NULL
ORDER  BY match_date, home_team;

SPOOL OFF
PROMPT === Script finished ===
