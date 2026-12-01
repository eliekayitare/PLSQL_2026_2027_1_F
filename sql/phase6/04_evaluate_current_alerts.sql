-- =====================================================================
-- Tactical Intelligence System
-- Phase 6 / Task 6.3 (part 2) : Evaluate Rule 6 on the REAL current data
--
-- Runs the nightly job TIS_NIGHTLY_ALERTS once now (in this session), then
-- a second time: the second run must add nothing (no duplicate alerts).
-- Losing streaks come from the real 2026/27 results; workload alerts can
-- only appear for players with matches in the last WORKLOAD_WINDOW_DAYS -
-- the newest player data (Transfermarkt) ends in May 2026, so 0 is the
-- honest result today.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase6/04_evaluate_current_alerts.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN alert_type FORMAT A14
COLUMN severity   FORMAT A9
COLUMN country    FORMAT A12
COLUMN league     FORMAT A22
COLUMN message    FORMAT A100 WORD_WRAPPED
COLUMN job_name   FORMAT A20
COLUMN status     FORMAT A10

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase6/phase6_step04_current_alerts.txt

SELECT TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI') AS evaluated_at,
       (SELECT TO_CHAR(MAX(match_date), 'YYYY-MM-DD') FROM matches) AS latest_match
FROM   dual;

PROMPT === 1. Run the nightly job now (same code as at 02:00) ===
EXEC DBMS_SCHEDULER.RUN_JOB('TIS_NIGHTLY_ALERTS', use_current_session => TRUE)
SELECT alert_type, severity, COUNT(*) AS open_alerts FROM alerts WHERE status = 'OPEN'
GROUP  BY alert_type, severity ORDER BY alert_type, severity;

PROMPT === 2. Run it again: must add nothing ===
SELECT COUNT(*) AS alerts_before FROM alerts;
EXEC DBMS_SCHEDULER.RUN_JOB('TIS_NIGHTLY_ALERTS', use_current_session => TRUE)
SELECT COUNT(*) AS alerts_after  FROM alerts;

PROMPT === 3. Current losing streaks by league ===
SELECT c.country, c.competition_name AS league, COUNT(*) AS teams_on_streak
FROM   alerts a
JOIN   matches m      ON m.match_id = a.match_id
JOIN   competitions c ON c.competition_id = m.competition_id
WHERE  a.alert_type = 'LOSING_STREAK' AND a.status = 'OPEN'
GROUP  BY c.country, c.competition_name ORDER BY teams_on_streak DESC, c.country;

PROMPT --- the longest current streaks
SELECT * FROM (
  SELECT a.severity, a.message FROM alerts a
  WHERE  a.alert_type = 'LOSING_STREAK' AND a.status = 'OPEN'
  ORDER  BY TO_NUMBER(REGEXP_SUBSTR(a.message, 'last ([0-9]+) matches', 1, 1, NULL, 1)) DESC, a.message)
WHERE ROWNUM <= 8;

PROMPT --- Premier League
SELECT a.severity, a.message
FROM   alerts a JOIN matches m ON m.match_id = a.match_id
JOIN   competitions c ON c.competition_id = m.competition_id AND c.fd_code = 'E0'
WHERE  a.alert_type = 'LOSING_STREAK' AND a.status = 'OPEN';

PROMPT === 4. Job history ===
SELECT job_name, status, TO_CHAR(actual_start_date, 'YYYY-MM-DD HH24:MI:SS') AS started
FROM   user_scheduler_job_run_details WHERE job_name = 'TIS_NIGHTLY_ALERTS'
ORDER  BY log_id;
SELECT job_name, enabled, state, TO_CHAR(next_run_date, 'YYYY-MM-DD HH24:MI') AS next_run
FROM   user_scheduler_jobs;

SPOOL OFF
PROMPT === Script finished ===
