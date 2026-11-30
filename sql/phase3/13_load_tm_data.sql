-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4d (part 2) : Load Transfermarkt players, appearances,
-- lineups and match events; close the TRANSFERMARKT run
--
-- Prediction (independent Python model of the same rules, staged data):
--   413,199 read = 365,133 loaded + 48,066 rejected
--   loaded : clubs 37, games 5,320, players 3,145, appearances 149,751,
--            lineup rows 139,366, events 67,514
--   rejected: NOT_IN_SCOPE 759 (clubs), NOT_PLAYED 46,751,
--            STARTER_WITHOUT_APPEARANCE 437, UNKNOWN_PLAYER 92 (lineups)
--            + 27 (events)
--
-- Run AS TACTICAL_ADMIN, from the project folder (after 12):
--     SQL> @sql/phase3/13_load_tm_data.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
SET TIMING ON
COLUMN source        FORMAT A14
COLUMN status        FORMAT A8
COLUMN target_table  FORMAT A18
COLUMN reason_code   FORMAT A27
COLUMN full_name     FORMAT A24
COLUMN team_name     FORMAT A14
COLUMN position      FORMAT A10
COLUMN sub_position  FORMAT A18
COLUMN card_type     FORMAT A13
COLUMN card_reason   FORMAT A22
COLUMN description_raw FORMAT A34

SPOOL docs/evidence/phase3/phase3_step04d2_load_tm_data.txt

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
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'TRANSFERMARKT' AND status = 'RUNNING';
  DBMS_OUTPUT.PUT_LINE('TRANSFERMARKT run ' || v_run);
  etl_load_pkg.load_tm_data(v_run);
END;
/
COMMIT;
SET TIMING OFF

PROMPT === 3. Both sources are now loaded and balanced ===
SELECT run_id, source, status, rows_read, rows_loaded, rows_rejected,
       CASE WHEN status = 'SUCCESS' THEN rows_read - rows_loaded - rows_rejected END AS missing
FROM   etl_runs ORDER BY run_id;

PROMPT === 4. Transfermarkt rejections by target and reason ===
SELECT target_table, reason_code, COUNT(*) AS rejected
FROM   rejected_records
WHERE  run_id = (SELECT run_id FROM etl_runs WHERE source = 'TRANSFERMARKT' AND status = 'SUCCESS')
GROUP  BY target_table, reason_code
ORDER  BY target_table, rejected DESC;

PROMPT === 5. What was loaded ===
SELECT 'players' AS table_name, COUNT(*) AS row_count FROM players UNION ALL
SELECT 'player_appearances',       COUNT(*) FROM player_appearances UNION ALL
SELECT '  of which started = Y',   COUNT(*) FROM player_appearances WHERE started = 'Y' UNION ALL
SELECT '  of which started = N',   COUNT(*) FROM player_appearances WHERE started = 'N' UNION ALL
SELECT '  started unknown (2012/13: no lineups in source)', COUNT(*) FROM player_appearances WHERE started IS NULL UNION ALL
SELECT 'match_events',             COUNT(*) FROM match_events;

PROMPT --- events by type, cards by parsed type
SELECT event_type, card_type, COUNT(*) AS events FROM match_events
GROUP  BY event_type, card_type ORDER BY event_type, card_type;

PROMPT --- the 5 most common parsed card reasons (from free text)
SELECT * FROM (SELECT card_reason, COUNT(*) AS cards FROM match_events
               WHERE  card_type IS NOT NULL GROUP BY card_reason ORDER BY 2 DESC) WHERE ROWNUM <= 5;

PROMPT --- spot check: free text -> structured columns
SELECT * FROM (SELECT description_raw, card_type, card_reason, season_card_number
               FROM   match_events WHERE card_type IS NOT NULL AND season_card_number >= 5
               ORDER  BY tm_event_id) WHERE ROWNUM <= 3;

PROMPT --- players by position (feeds the Starting XI optimiser)
SELECT position, COUNT(*) AS players FROM players GROUP BY position ORDER BY 2 DESC;

PROMPT --- spot check: most Premier League minutes since 2012/13
SELECT * FROM (
  SELECT p.full_name, p.sub_position, COUNT(*) AS apps, SUM(a.minutes_played) AS minutes,
         SUM(a.goals) AS goals, SUM(a.yellow_cards) AS yellows, SUM(a.red_cards) AS reds
  FROM   player_appearances a JOIN players p ON p.player_id = a.player_id
  GROUP  BY p.full_name, p.sub_position
  ORDER  BY minutes DESC)
WHERE ROWNUM <= 5;

PROMPT --- every appearance's team played in that match (expected: 0)
SELECT COUNT(*) AS wrong_team
FROM   player_appearances a JOIN matches m ON m.match_id = a.match_id
WHERE  a.team_id NOT IN (m.home_team_id, m.away_team_id);

SPOOL OFF
PROMPT === Script finished ===
