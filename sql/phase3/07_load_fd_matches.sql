-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4b (part 2) : Load the football-data.co.uk matches
--
-- Recompiles ETL_LOAD_PKG (adds load_fd_matches), runs it on the RUNNING
-- FOOTBALL_DATA run and commits. The run can only be closed as SUCCESS if
-- rows_read = rows_loaded + rows_rejected (enforced by a CHECK constraint).
--
-- Prediction from an independent Python model of the same rules
-- (revised rule, script 11):
--     265,274 read = 264,996 loaded + 278 rejected,
--     plus 31 rejected parts of loaded matches (20 statistics, 11 odds)
--
-- Run AS TACTICAL_ADMIN, from the project folder (after 06):
--     SQL> @sql/phase3/07_load_fd_matches.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
SET TIMING ON
COLUMN reason_code      FORMAT A20
COLUMN reason_text      FORMAT A70 WORD_WRAPPED
COLUMN source_file      FORMAT A28
COLUMN raw_start        FORMAT A70
COLUMN competition_name FORMAT A28
COLUMN country          FORMAT A12
COLUMN source           FORMAT A14
COLUMN status           FORMAT A8
COLUMN home             FORMAT A16
COLUMN away             FORMAT A16
COLUMN referee          FORMAT A14
COLUMN bookmaker        FORMAT A9

SPOOL docs/evidence/phase3/phase3_step04b2_load_fd_matches.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

PROMPT === 1. Recompile ETL_LOAD_PKG ===
@@etl_load_pkg.sql
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'ETL_LOAD_PKG' ORDER BY object_type;

PROMPT === 2. Load (one transaction: all or nothing) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'RUNNING';
  DBMS_OUTPUT.PUT_LINE('FOOTBALL_DATA run ' || v_run);
  etl_load_pkg.load_fd_matches(v_run);
END;
/
COMMIT;
SET TIMING OFF

PROMPT === 3. The run is closed and balanced ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected,
       rows_read - rows_loaded - rows_rejected AS missing
FROM   etl_runs ORDER BY run_id;

PROMPT === 4. Why rows (MATCHES) or parts (MATCH_TEAM_STATS, MATCH_ODDS) were rejected ===
COLUMN target_table FORMAT A16
SELECT target_table, reason_code, COUNT(*) AS rejected, MIN(reason_text) AS reason_text
FROM   rejected_records
WHERE  run_id = (SELECT MAX(run_id) FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'SUCCESS')
GROUP  BY target_table, reason_code
ORDER  BY DECODE(target_table, 'MATCHES', 1, 2), rejected DESC, reason_code;

PROMPT --- one example per reason (first 70 characters of the raw line)
SELECT reason_code, source_file, source_line, SUBSTR(DBMS_LOB.SUBSTR(raw_record, 70, 1), 1, 70) AS raw_start
FROM  (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY reason_code ORDER BY source_file, source_line) AS rn
       FROM   rejected_records r)
WHERE  rn = 1
ORDER  BY reason_code;

PROMPT === 5. What was loaded ===
SELECT 'matches' AS table_name, COUNT(*) AS row_count FROM matches UNION ALL
SELECT 'match_team_stats',      COUNT(*) FROM match_team_stats      UNION ALL
SELECT 'match_odds',            COUNT(*) FROM match_odds;

PROMPT --- matches per competition
SELECT c.country, c.competition_name, COUNT(*) AS matches,
       MIN(m.match_date) AS first_match, MAX(m.match_date) AS last_match
FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
GROUP  BY c.country, c.competition_name, c.tier
ORDER  BY COUNT(*) DESC;

PROMPT --- odds per bookmaker
SELECT bookmaker, COUNT(*) AS matches_priced FROM match_odds GROUP BY bookmaker ORDER BY bookmaker;

PROMPT --- spot check: the last 5 Premier League matches loaded
SELECT * FROM (
  SELECT m.match_date, h.team_name AS home, m.home_goals || '-' || m.away_goals AS score,
         a.team_name AS away, r.referee_name AS referee, m.result
  FROM   matches m
  JOIN   competitions c ON c.competition_id = m.competition_id AND c.fd_code = 'E0'
  JOIN   teams h ON h.team_id = m.home_team_id
  JOIN   teams a ON a.team_id = m.away_team_id
  LEFT   JOIN referees r ON r.referee_id = m.referee_id
  ORDER  BY m.match_date DESC, h.team_name)
WHERE ROWNUM <= 5;

PROMPT --- matches with statistics for only ONE side (the file had values for one team only)
SELECT COUNT(*) AS matches_with_one_side_only
FROM  (SELECT match_id FROM match_team_stats GROUP BY match_id HAVING COUNT(*) <> 2);

SPOOL OFF
PROMPT === Script finished ===
