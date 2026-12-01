-- =====================================================================
-- Tactical Intelligence System
-- Phase 9 / Task 9.3a : load the staged fixtures (the RUNNING FD_FIXTURES run)
--
-- Before (PowerShell, venv active):
--     python -m etl.download_sources --source fixtures
--     python -m etl.load_staging --source fixtures
-- Then AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase9/03_load_fixtures.sql
-- Evidence: docs/evidence/phase9/phase9_step03_load_fixtures.txt
-- (APPENDED: fixtures are loaded again every week, each load is kept).
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN source        FORMAT A12
COLUMN target_table  FORMAT A12
COLUMN reason_code   FORMAT A20
COLUMN reason_text   FORMAT A70
COLUMN country       FORMAT A12
COLUMN competition   FORMAT A20
COLUMN home_team     FORMAT A20
COLUMN away_team     FORMAT A20
COLUMN referee       FORMAT A16
COLUMN kickoff       FORMAT A7

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase9/phase9_step03_load_fixtures.txt APPEND

PROMPT
PROMPT ==== Load fixtures ====
SELECT TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') AS run_at FROM dual;

PROMPT === 1. Load (one transaction: all or nothing) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'FD_FIXTURES' AND status = 'RUNNING';
  DBMS_OUTPUT.PUT_LINE('FD_FIXTURES run ' || v_run);
  etl_fixtures_pkg.load_fd_fixtures(v_run);
EXCEPTION
  -- nothing staged: the script then only REPORTS on the latest load
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No RUNNING FD_FIXTURES run - nothing new to load (to load new fixtures: '
                         || 'python -m etl.load_staging --source fixtures). Report on the latest load:');
END;
/
COMMIT;

PROMPT === 2. The run is closed and balanced ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected,
       rows_read - rows_loaded - rows_rejected AS missing
FROM   etl_runs WHERE source = 'FD_FIXTURES' ORDER BY run_id;

PROMPT === 3. Why rows of this run were rejected ===
SELECT target_table, reason_code, COUNT(*) AS rejected, MIN(reason_text) AS reason_text
FROM   rejected_records
WHERE  run_id = (SELECT MAX(run_id) FROM etl_runs WHERE source = 'FD_FIXTURES')
GROUP  BY target_table, reason_code ORDER BY 1, 3 DESC;

PROMPT --- every rejected fixture, as it appears in the source file
COLUMN source_text FORMAT A110
SELECT source_line AS line, reason_code, SUBSTR(raw_record, 1, 110) AS source_text
FROM   rejected_records
WHERE  run_id = (SELECT MAX(run_id) FROM etl_runs WHERE source = 'FD_FIXTURES') AND target_table = 'MATCHES'
ORDER  BY source_file, source_line;

PROMPT === 4. Scheduled matches per competition ===
SELECT c.country, c.competition_name AS competition, COUNT(*) AS scheduled,
       TO_CHAR(MIN(m.match_date), 'YYYY-MM-DD') AS first_date, TO_CHAR(MAX(m.match_date), 'YYYY-MM-DD') AS last_date
FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
WHERE  m.match_status = 'SCHEDULED'
GROUP  BY c.country, c.competition_name ORDER BY 1, 2;

PROMPT === 5. Premier League fixtures with the market's pre-match odds ===
SELECT TO_CHAR(m.match_date, 'YYYY-MM-DD') AS match_date, m.kickoff_time AS kickoff,
       h.team_name AS home_team, a.team_name AS away_team, r.referee_name AS referee,
       o.home_odds, o.draw_odds, o.away_odds
FROM   matches m
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   teams h ON h.team_id = m.home_team_id
JOIN   teams a ON a.team_id = m.away_team_id
LEFT   JOIN referees r ON r.referee_id = m.referee_id
LEFT   JOIN match_odds o ON o.match_id = m.match_id AND o.bookmaker = 'AVG'
WHERE  m.match_status = 'SCHEDULED' AND c.fd_code = 'E0'
ORDER  BY m.match_date, m.kickoff_time, h.team_name;

SPOOL OFF
PROMPT === Script finished ===
