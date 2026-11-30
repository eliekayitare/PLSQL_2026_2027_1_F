-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4c (part 2) : Link Transfermarkt to football-data
--
-- Runs ETL_LOAD_PKG.link_transfermarkt on the RUNNING TRANSFERMARKT run:
-- club -> team by voting (same date + same score), Transfermarkt club ids
-- and spellings recorded, every Premier League game linked to its match.
--
-- Prediction (independent Python prototype on the staged data):
--   37 clubs, all unambiguous; 5,320 of 5,320 games linked; 0 score differences
--
-- Run AS TACTICAL_ADMIN, from the project folder (after 09):
--     SQL> @sql/phase3/10_link_transfermarkt.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN club_name     FORMAT A26
COLUMN team_name     FORMAT A18
COLUMN source_name   FORMAT A26
COLUMN season_label  FORMAT A8
COLUMN home          FORMAT A14
COLUMN away          FORMAT A14

SPOOL docs/evidence/phase3/phase3_step04c2_link_transfermarkt.txt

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

PROMPT === 2. Link (first call) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'TRANSFERMARKT' AND status = 'RUNNING';
  DBMS_OUTPUT.PUT_LINE('TRANSFERMARKT run ' || v_run);
  etl_load_pkg.link_transfermarkt(v_run);
END;
/

PROMPT === 3. The voting evidence (shown before COMMIT empties the work table) ===
SELECT x.club_id, x.club_name, t.team_name, x.votes, x.runner_up_votes,
       ROUND(x.votes / GREATEST(x.runner_up_votes, 1), 1) AS ratio
FROM   etl_tm_club_map x JOIN teams t ON t.team_id = x.team_id
ORDER  BY t.team_name;

COMMIT;

PROMPT === 4. Second call: must change nothing (idempotent) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'TRANSFERMARKT' AND status = 'RUNNING';
  etl_load_pkg.link_transfermarkt(v_run);
END;
/
COMMIT;

PROMPT === 5. Verification ===
SELECT (SELECT COUNT(*) FROM teams WHERE tm_club_id IS NOT NULL)            AS teams_with_tm_id,
       (SELECT COUNT(*) FROM team_name_map WHERE source = 'TRANSFERMARKT')  AS tm_spellings,
       (SELECT COUNT(*) FROM matches WHERE tm_game_id IS NOT NULL)          AS linked_matches
FROM   dual;

PROMPT --- Premier League matches per season: all / linked to Transfermarkt
SELECT s.season_label, COUNT(*) AS pl_matches, COUNT(m.tm_game_id) AS linked
FROM   matches m
JOIN   seasons s      ON s.season_id = m.season_id
JOIN   competitions c ON c.competition_id = m.competition_id AND c.tm_code = 'GB1'
WHERE  s.start_year >= 2010
GROUP  BY s.season_label, s.start_year
ORDER  BY s.start_year;

PROMPT --- spot check: one linked match, as both sources describe it
SELECT * FROM (
  SELECT m.match_date, h.team_name AS home, m.home_goals || '-' || m.away_goals AS score,
         a.team_name AS away, m.tm_game_id,
         g.home_club_name || ' ' || g.home_goals || '-' || g.away_goals || ' ' || g.away_club_name AS transfermarkt_says
  FROM   matches m
  JOIN   teams h ON h.team_id = m.home_team_id
  JOIN   teams a ON a.team_id = m.away_team_id
  JOIN   v_tm_games_typed g ON g.game_id = m.tm_game_id
  WHERE  m.tm_game_id IS NOT NULL
  ORDER  BY m.match_date DESC)
WHERE ROWNUM <= 3;

SPOOL OFF
PROMPT === Script finished ===
