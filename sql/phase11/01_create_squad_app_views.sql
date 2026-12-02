-- =====================================================================
-- Tactical Intelligence System
-- Phase 11 / Task 11.3 : Views the Squad page reads
--
--   V_APP_INJURIES       injuries         (medical: filtered by who is signed in)
--   V_APP_FITNESS        fitness tests    (medical: filtered by who is signed in)
--   V_APP_SCOUT_REPORTS  scout grades     (filtered by who is signed in)
--   V_APP_PLAYER_MATCHES the matches each player played (football facts)
--
-- The app connects as TACTICAL_APP for EVERY user, so a plain view would
-- show every club's medical data to every user. These views instead read
-- the identity Oracle stamped on the session at sign-in (CLIENT_IDENTIFIER,
-- the same value TIS_SECURITY_PKG.authorize checks), so the DATABASE
-- decides which rows a user sees - not the web page:
--     ADMIN  every row
--     COACH  players of their own club only
--     SCOUT  no medical data; their own scout reports only
--     nobody signed in, or an INACTIVE account: no rows at all
--
-- Writes still go through TIS_SQUAD_PKG only. AI_READER gets none of these.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase11/01_create_squad_app_views.sql
--     SQL> @sql/tests/test_squad_app_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A22
COLUMN table_name  FORMAT A22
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

SPOOL docs/evidence/phase11/phase11_step03_squad_app_views.txt

-- ---------------------------------------------------------------------
-- Injuries: ADMIN all, COACH own club, SCOUT none
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_injuries AS
SELECT i.injury_id, i.player_id, p.full_name, p.position, p.current_team_id AS team_id, t.team_name,
       i.injury_type, i.start_date, i.expected_return, i.end_date,
       CASE WHEN i.end_date IS NULL THEN 'OPEN' ELSE 'CLOSED' END AS injury_status,
       NVL(i.end_date, TRUNC(SYSDATE)) - i.start_date             AS days_out,
       i.notes, r.username AS recorded_by, i.recorded_at
FROM   injuries i
JOIN   players p    ON p.player_id = i.player_id
LEFT JOIN teams t   ON t.team_id = p.current_team_id
JOIN   app_users r  ON r.user_id = i.recorded_by
JOIN   app_users me ON me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
                   AND me.status = 'ACTIVE'
WHERE  me.role_code = 'ADMIN'
   OR (me.role_code = 'COACH' AND p.current_team_id = me.team_id);

COMMENT ON TABLE v_app_injuries IS 'Injuries the signed-in user may see: ADMIN all, COACH own club, SCOUT none';

-- ---------------------------------------------------------------------
-- Fitness assessments: same rule as injuries
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_fitness AS
SELECT f.assessment_id, f.player_id, p.full_name, p.position, p.current_team_id AS team_id, t.team_name,
       f.assessment_date, f.fitness_score, f.notes, r.username AS recorded_by, f.recorded_at
FROM   fitness_assessments f
JOIN   players p    ON p.player_id = f.player_id
LEFT JOIN teams t   ON t.team_id = p.current_team_id
JOIN   app_users r  ON r.user_id = f.recorded_by
JOIN   app_users me ON me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
                   AND me.status = 'ACTIVE'
WHERE  me.role_code = 'ADMIN'
   OR (me.role_code = 'COACH' AND p.current_team_id = me.team_id);

COMMENT ON TABLE v_app_fitness IS 'Fitness assessments the signed-in user may see: ADMIN all, COACH own club, SCOUT none';

-- ---------------------------------------------------------------------
-- Scout reports: ADMIN all, SCOUT their own, COACH those on their players
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_scout_reports AS
SELECT s.report_id, s.player_id, p.full_name, p.position, p.current_team_id AS team_id, t.team_name,
       s.match_id, m.match_date, ht.team_name AS home_team, at.team_name AS away_team,
       m.home_goals, m.away_goals, s.grade, s.comments, sc.username AS scout, s.created_at
FROM   scout_reports s
JOIN   players p     ON p.player_id = s.player_id
LEFT JOIN teams t    ON t.team_id = p.current_team_id
LEFT JOIN matches m  ON m.match_id = s.match_id
LEFT JOIN teams ht   ON ht.team_id = m.home_team_id
LEFT JOIN teams at   ON at.team_id = m.away_team_id
JOIN   app_users sc  ON sc.user_id = s.scout_id
JOIN   app_users me  ON me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
                    AND me.status = 'ACTIVE'
WHERE  me.role_code = 'ADMIN'
   OR (me.role_code = 'SCOUT' AND s.scout_id = me.user_id)
   OR (me.role_code = 'COACH' AND p.current_team_id = me.team_id);

COMMENT ON TABLE v_app_scout_reports IS 'Scout grades the signed-in user may see: ADMIN all, SCOUT own, COACH on own players';

-- ---------------------------------------------------------------------
-- The matches each player played (public football facts, no filter):
-- a scout grades a player for one of these matches.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_player_matches AS
SELECT a.player_id, a.match_id, m.match_date, c.competition_name, se.season_label,
       a.team_id, t.team_name,
       CASE WHEN m.home_team_id = a.team_id THEN 'H' ELSE 'A' END                     AS venue,
       o.team_name                                                                     AS opponent,
       CASE WHEN m.home_team_id = a.team_id THEN m.home_goals ELSE m.away_goals END   AS goals_for,
       CASE WHEN m.home_team_id = a.team_id THEN m.away_goals ELSE m.home_goals END   AS goals_against,
       a.started, a.minutes_played, a.goals, a.assists, a.yellow_cards, a.red_cards
FROM   player_appearances a
JOIN   matches m      ON m.match_id = a.match_id
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   seasons se     ON se.season_id = m.season_id
JOIN   teams t        ON t.team_id = a.team_id
JOIN   teams o        ON o.team_id = CASE WHEN m.home_team_id = a.team_id THEN m.away_team_id ELSE m.home_team_id END;

COMMENT ON TABLE v_app_player_matches IS 'Every match a player played: date, opponent, score, minutes, goals, cards';

-- ---------------------------------------------------------------------
-- Grants: the app only (never the AI account: medical data)
-- ---------------------------------------------------------------------
GRANT SELECT ON v_app_injuries       TO tis_app_role;
GRANT SELECT ON v_app_fitness        TO tis_app_role;
GRANT SELECT ON v_app_scout_reports  TO tis_app_role;
GRANT SELECT ON v_app_player_matches TO tis_app_role;

SELECT object_name, status FROM user_objects
WHERE  object_type = 'VIEW' AND object_name LIKE 'V\_APP\_%' ESCAPE '\' ORDER BY object_name;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  table_name LIKE 'V\_APP\_%' ESCAPE '\' ORDER BY table_name, grantee;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_squad_app_views.sql ===
