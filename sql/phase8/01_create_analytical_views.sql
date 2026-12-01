-- =====================================================================
-- Tactical Intelligence System
-- Phase 8 / Task 8.1 : Analytical views (requirement 9) and V_AI_* views
--
--   V_TEAM_MATCHES          every played match from each team's side (W/D/L, points)
--   V_LEAGUE_TABLE          standings per competition and season, computed from results
--   V_TEAM_FORM             each team's last 5 results (proposal question 4)
--   V_HOME_ADVANTAGE        home / draw / away win share per competition and season
--   V_REFEREE_STATS         cards and fouls per match by referee (question 5)
--   V_TEAM_DISCIPLINE       cards and fouls per match by team and season (question 4)
--   V_PLAYER_SEASON_STATS   appearances, starts, minutes, goals, cards per player season
--   V_SQUAD_STATUS          current squads: availability, injury, ban, fitness (coach use)
--
--   V_AI_*                  the ONLY objects the read-only AI account may read:
--                           curated football facts, no users, no audit, no medical data
--
-- Note: standings are computed from results only. Points deductions decided
-- by leagues (e.g. for financial breaches) are not in the source data.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase8/01_create_analytical_views.sql
--     SQL> @sql/tests/test_analytical_views.sql
--     PS>  python -m tests.test_view_access
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A26
COLUMN object_type FORMAT A10
COLUMN table_name  FORMAT A26
COLUMN grantee     FORMAT A16
COLUMN privilege   FORMAT A10

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase8/phase8_step01_analytical_views.txt

-- ---------------------------------------------------------------------
-- Every played match from each team's point of view
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_team_matches AS
SELECT m.match_id, m.competition_id, m.season_id, m.match_date,
       m.home_team_id AS team_id, m.away_team_id AS opponent_id, 'H' AS venue,
       m.home_goals AS goals_for, m.away_goals AS goals_against,
       DECODE(m.result, 'H', 'W', 'D', 'D', 'A', 'L') AS outcome,
       DECODE(m.result, 'H', 3, 'D', 1, 0)            AS points
FROM   matches m WHERE m.match_status = 'PLAYED'
UNION ALL
SELECT m.match_id, m.competition_id, m.season_id, m.match_date,
       m.away_team_id, m.home_team_id, 'A',
       m.away_goals, m.home_goals,
       DECODE(m.result, 'A', 'W', 'D', 'D', 'H', 'L'),
       DECODE(m.result, 'A', 3, 'D', 1, 0)
FROM   matches m WHERE m.match_status = 'PLAYED';

COMMENT ON TABLE v_team_matches IS 'Every played match from each team''s side: goals for/against, W/D/L, points (3/1/0)';

-- ---------------------------------------------------------------------
-- League tables (league competitions: those with a tier)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_league_table AS
SELECT c.country, c.competition_name, se.season_label, t.team_name,
       RANK() OVER (PARTITION BY x.competition_id, x.season_id
                    ORDER BY x.points DESC, x.goals_for - x.goals_against DESC, x.goals_for DESC) AS position,
       x.played, x.won, x.drawn, x.lost, x.goals_for, x.goals_against,
       x.goals_for - x.goals_against AS goal_difference, x.points,
       x.competition_id, x.season_id, x.team_id, se.start_year
FROM  (SELECT competition_id, season_id, team_id,
              COUNT(*) AS played,
              SUM(CASE outcome WHEN 'W' THEN 1 ELSE 0 END) AS won,
              SUM(CASE outcome WHEN 'D' THEN 1 ELSE 0 END) AS drawn,
              SUM(CASE outcome WHEN 'L' THEN 1 ELSE 0 END) AS lost,
              SUM(goals_for) AS goals_for, SUM(goals_against) AS goals_against,
              SUM(points) AS points
       FROM   v_team_matches GROUP BY competition_id, season_id, team_id) x
JOIN   competitions c ON c.competition_id = x.competition_id AND c.tier IS NOT NULL
JOIN   seasons se     ON se.season_id = x.season_id
JOIN   teams t        ON t.team_id = x.team_id;

COMMENT ON TABLE v_league_table IS 'Standings computed from results (3 points a win); ties ordered by goal difference, then goals scored';

-- ---------------------------------------------------------------------
-- Form: the last 5 results of every team (oldest -> newest)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_team_form AS
SELECT t.team_name, t.country,
       LISTAGG(r.outcome, '') WITHIN GROUP (ORDER BY r.match_date, r.match_id) AS last5,
       SUM(r.points)       AS points_last5,
       SUM(r.goals_for)    AS goals_for_last5,
       SUM(r.goals_against) AS goals_against_last5,
       MAX(r.match_date)   AS last_match_date,
       r.team_id
FROM  (SELECT tm.*, ROW_NUMBER() OVER (PARTITION BY tm.team_id ORDER BY tm.match_date DESC, tm.match_id DESC) AS rn
       FROM   v_team_matches tm) r
JOIN   teams t ON t.team_id = r.team_id
WHERE  r.rn <= 5
GROUP  BY t.team_name, t.country, r.team_id;

COMMENT ON TABLE v_team_form IS 'Each team''s last 5 results across all loaded competitions, e.g. WWDLW (oldest first)';

-- ---------------------------------------------------------------------
-- Home advantage per competition and season
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_home_advantage AS
SELECT c.country, c.competition_name, se.season_label, COUNT(*) AS matches,
       ROUND(100 * AVG(CASE m.result WHEN 'H' THEN 1 ELSE 0 END), 1) AS home_win_pct,
       ROUND(100 * AVG(CASE m.result WHEN 'D' THEN 1 ELSE 0 END), 1) AS draw_pct,
       ROUND(100 * AVG(CASE m.result WHEN 'A' THEN 1 ELSE 0 END), 1) AS away_win_pct,
       ROUND(AVG(m.home_goals + m.away_goals), 2)                    AS goals_per_match,
       se.start_year
FROM   matches m
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   seasons se     ON se.season_id = m.season_id
WHERE  m.match_status = 'PLAYED'
GROUP  BY c.country, c.competition_name, se.season_label, se.start_year;

COMMENT ON TABLE v_home_advantage IS 'Share of home wins, draws and away wins, and goals per match, per competition and season';

-- ---------------------------------------------------------------------
-- Referees: how strict? (matches with recorded statistics only)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_referee_stats AS
SELECT r.referee_name,
       COUNT(*)                                       AS matches,
       ROUND(AVG(s.yellows), 2)                       AS yellows_per_match,
       ROUND(AVG(s.reds), 3)                          AS reds_per_match,
       ROUND(AVG(s.fouls), 1)                         AS fouls_per_match,
       ROUND(100 * AVG(CASE m.result WHEN 'H' THEN 1 ELSE 0 END), 1) AS home_win_pct,
       MIN(m.match_date) AS first_match, MAX(m.match_date) AS last_match
FROM   matches m
JOIN   referees r ON r.referee_id = m.referee_id
JOIN  (SELECT match_id, SUM(yellow_cards) AS yellows, SUM(red_cards) AS reds, SUM(fouls) AS fouls
       FROM   match_team_stats GROUP BY match_id HAVING COUNT(*) = 2) s ON s.match_id = m.match_id
GROUP  BY r.referee_name;

COMMENT ON TABLE v_referee_stats IS 'Per referee: matches, yellow and red cards per match, fouls per match, home win share';

-- ---------------------------------------------------------------------
-- Team discipline per competition and season
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_team_discipline AS
SELECT c.country, c.competition_name, se.season_label, t.team_name,
       COUNT(*)                         AS matches,
       SUM(s.yellow_cards)              AS yellows,
       SUM(s.red_cards)                 AS reds,
       ROUND(AVG(s.yellow_cards), 2)    AS yellows_per_match,
       ROUND(AVG(s.fouls), 1)           AS fouls_per_match,
       se.start_year, s.team_id
FROM   match_team_stats s
JOIN   matches m      ON m.match_id = s.match_id
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   seasons se     ON se.season_id = m.season_id
JOIN   teams t        ON t.team_id = s.team_id
GROUP  BY c.country, c.competition_name, se.season_label, se.start_year, t.team_name, s.team_id;

COMMENT ON TABLE v_team_discipline IS 'Per team and season: yellow and red cards, cards and fouls per match';

-- ---------------------------------------------------------------------
-- Player seasons (Premier League appearances)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_player_season_stats AS
SELECT p.full_name, p.position, p.sub_position, se.season_label, t.team_name,
       COUNT(*)                                          AS appearances,
       SUM(CASE WHEN a.started = 'Y' THEN 1 ELSE 0 END)  AS starts,
       SUM(a.minutes_played)                             AS minutes,
       SUM(a.goals)                                      AS goals,
       SUM(a.assists)                                    AS assists,
       SUM(a.yellow_cards)                               AS yellow_cards,
       SUM(a.red_cards)                                  AS red_cards,
       CASE WHEN SUM(a.goals) > 0 THEN ROUND(SUM(a.minutes_played) / SUM(a.goals)) END AS minutes_per_goal,
       se.start_year, a.player_id, a.team_id
FROM   player_appearances a
JOIN   matches m  ON m.match_id = a.match_id
JOIN   seasons se ON se.season_id = m.season_id
JOIN   players p  ON p.player_id = a.player_id
JOIN   teams t    ON t.team_id = a.team_id
GROUP  BY p.full_name, p.position, p.sub_position, se.season_label, se.start_year, t.team_name, a.player_id, a.team_id;

COMMENT ON TABLE v_player_season_stats IS 'Per player, season and club: appearances, starts, minutes, goals, assists, cards';

-- ---------------------------------------------------------------------
-- Current squads (for coaches): availability and why
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_squad_status AS
SELECT t.team_name, p.full_name, p.position, p.sub_position, p.status,
       (SELECT i.injury_type FROM injuries i WHERE i.player_id = p.player_id AND i.end_date IS NULL) AS open_injury,
       (SELECT i.expected_return FROM injuries i WHERE i.player_id = p.player_id AND i.end_date IS NULL) AS expected_return,
       (SELECT SUM(s.matches_banned - s.matches_served) FROM suspensions s
        WHERE  s.player_id = p.player_id AND s.status = 'ACTIVE') AS ban_matches_left,
       (SELECT f.fitness_score FROM fitness_assessments f WHERE f.player_id = p.player_id
        ORDER BY f.assessment_date DESC FETCH FIRST 1 ROW ONLY) AS latest_fitness,
       (SELECT MAX(m.match_date) FROM player_appearances a JOIN matches m ON m.match_id = a.match_id
        WHERE  a.player_id = p.player_id) AS last_appearance,
       p.player_id, p.current_team_id AS team_id
FROM   players p JOIN teams t ON t.team_id = p.current_team_id;

COMMENT ON TABLE v_squad_status IS 'Current squad of each club: availability status, open injury, remaining ban, latest fitness';

-- =====================================================================
-- V_AI_* : what the read-only AI assistant may see (football facts only)
-- =====================================================================
CREATE OR REPLACE VIEW v_ai_match_results AS
SELECT m.match_date, c.country, c.competition_name, se.season_label,
       h.team_name AS home_team, a.team_name AS away_team,
       m.home_goals, m.away_goals, m.result, r.referee_name, m.attendance
FROM   matches m
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   seasons se     ON se.season_id = m.season_id
JOIN   teams h        ON h.team_id = m.home_team_id
JOIN   teams a        ON a.team_id = m.away_team_id
LEFT   JOIN referees r ON r.referee_id = m.referee_id
WHERE  m.match_status = 'PLAYED';

CREATE OR REPLACE VIEW v_ai_league_table AS
SELECT country, competition_name, season_label, start_year, position, team_name,
       played, won, drawn, lost, goals_for, goals_against, goal_difference, points
FROM   v_league_table;

CREATE OR REPLACE VIEW v_ai_team_form AS
SELECT team_name, country, last5, points_last5, goals_for_last5, goals_against_last5, last_match_date
FROM   v_team_form;

CREATE OR REPLACE VIEW v_ai_home_advantage AS
SELECT country, competition_name, season_label, start_year, matches,
       home_win_pct, draw_pct, away_win_pct, goals_per_match
FROM   v_home_advantage;

CREATE OR REPLACE VIEW v_ai_referee_stats AS
SELECT referee_name, matches, yellows_per_match, reds_per_match, fouls_per_match,
       home_win_pct, first_match, last_match
FROM   v_referee_stats;

CREATE OR REPLACE VIEW v_ai_team_discipline AS
SELECT country, competition_name, season_label, start_year, team_name,
       matches, yellows, reds, yellows_per_match, fouls_per_match
FROM   v_team_discipline;

CREATE OR REPLACE VIEW v_ai_player_season_stats AS
SELECT full_name, position, sub_position, season_label, start_year, team_name,
       appearances, starts, minutes, goals, assists, yellow_cards, red_cards, minutes_per_goal
FROM   v_player_season_stats;

COMMENT ON TABLE v_ai_match_results       IS 'Played matches: date, competition, season, teams, score, result (H/D/A), referee';
COMMENT ON TABLE v_ai_league_table        IS 'League standings per competition and season, computed from results';
COMMENT ON TABLE v_ai_team_form           IS 'Each team''s last 5 results (W/D/L, oldest first) and points from them';
COMMENT ON TABLE v_ai_home_advantage      IS 'Home win %, draw %, away win % and goals per match per competition and season';
COMMENT ON TABLE v_ai_referee_stats       IS 'Referee strictness: cards and fouls per match';
COMMENT ON TABLE v_ai_team_discipline     IS 'Team cards and fouls per competition and season';
COMMENT ON TABLE v_ai_player_season_stats IS 'Premier League player seasons (2012/13 - 2025/26): appearances, minutes, goals, assists, cards';

-- =====================================================================
-- Grants: the AI reads V_AI_* only; the app reads all analytical views
-- =====================================================================
BEGIN
  FOR v IN (SELECT view_name FROM user_views WHERE view_name LIKE 'V\_AI\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO tis_ai_read_role';
  END LOOP;
  FOR v IN (SELECT view_name FROM user_views
            WHERE  view_name IN ('V_TEAM_MATCHES', 'V_LEAGUE_TABLE', 'V_TEAM_FORM', 'V_HOME_ADVANTAGE',
                                 'V_REFEREE_STATS', 'V_TEAM_DISCIPLINE', 'V_PLAYER_SEASON_STATS', 'V_SQUAD_STATUS')
               OR  view_name LIKE 'V\_AI\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO tis_app_role';
  END LOOP;
END;
/

SELECT object_name, object_type, status FROM user_objects
WHERE  object_type = 'VIEW' AND object_name NOT LIKE 'V\_FD\_%' ESCAPE '\' AND object_name NOT LIKE 'V\_TM\_%' ESCAPE '\'
ORDER  BY object_name;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  grantee = 'TIS_AI_READ_ROLE' ORDER BY table_name;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_analytical_views.sql ===
