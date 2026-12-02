-- =====================================================================
-- Tactical Intelligence System
-- Phase 11 / Task 11.5 : Views the Lineups page reads
--
--   V_APP_FORMATIONS       the 11 formations and their 11 slots (reference data)
--   V_APP_LINEUPS          lineups, with match, formation and player counts
--   V_APP_LINEUP_PLAYERS   who is in each lineup, in which slot
--
-- Lineups are a club's tactical plans, so - like the squad views of
-- Task 11.3 - the rows a user sees are decided by Oracle from the
-- identity stamped on the session at sign-in (CLIENT_IDENTIFIER):
--     ADMIN  every club
--     COACH  their own club only
--     SCOUT  none
--     nobody signed in, or an INACTIVE account: none
--
-- Writes still go through TIS_LINEUP_PKG only (Rule 5: no INJURED or
-- SUSPENDED player, ORA-20004). AI_READER gets none of these.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase11/02_create_lineup_app_views.sql
--     SQL> @sql/tests/test_lineup_app_views.sql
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

SPOOL docs/evidence/phase11/phase11_step05_lineup_app_views.txt

-- ---------------------------------------------------------------------
-- Formations: public reference data
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_formations AS
SELECT f.formation_code, f.description, s.slot_no, s.slot_label, s.sub_position
FROM   formations f
JOIN   formation_slots s ON s.formation_code = f.formation_code;

COMMENT ON TABLE v_app_formations IS 'Each formation with its 11 slots (slot 1 = goalkeeper; each line listed right to left)';

-- ---------------------------------------------------------------------
-- Lineups: ADMIN all, COACH own club, SCOUT none
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_lineups AS
SELECT l.lineup_id, l.team_id, t.team_name, l.match_id, m.match_date, m.match_status,
       c.competition_name, ht.team_name AS home_team, at.team_name AS away_team,
       l.formation_code, l.status, l.notes, u.username AS created_by, l.created_at, l.confirmed_at,
       (SELECT COUNT(*) FROM lineup_players lp WHERE lp.lineup_id = l.lineup_id AND lp.is_starter = 'Y') AS starters,
       (SELECT COUNT(*) FROM lineup_players lp WHERE lp.lineup_id = l.lineup_id AND lp.is_starter = 'N') AS substitutes
FROM   lineups l
JOIN   teams t            ON t.team_id = l.team_id
LEFT JOIN matches m       ON m.match_id = l.match_id
LEFT JOIN competitions c  ON c.competition_id = m.competition_id
LEFT JOIN teams ht        ON ht.team_id = m.home_team_id
LEFT JOIN teams at        ON at.team_id = m.away_team_id
JOIN   app_users u        ON u.user_id = l.created_by
JOIN   app_users me       ON me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
                         AND me.status = 'ACTIVE'
WHERE  me.role_code = 'ADMIN'
   OR (me.role_code = 'COACH' AND l.team_id = me.team_id);

COMMENT ON TABLE v_app_lineups IS 'Lineups the signed-in user may see: ADMIN all, COACH own club, SCOUT none';

-- ---------------------------------------------------------------------
-- Players in each lineup (same rule), with the slot they fill and their
-- CURRENT status (a player injured after being picked shows up here)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_lineup_players AS
SELECT lp.lineup_id, l.team_id, lp.player_id, p.full_name, p.position, p.sub_position,
       p.status AS player_status, lp.is_starter, lp.slot_no, fs.slot_label,
       fs.sub_position AS slot_position
FROM   lineup_players lp
JOIN   lineups l              ON l.lineup_id = lp.lineup_id
JOIN   players p              ON p.player_id = lp.player_id
LEFT JOIN formation_slots fs  ON fs.formation_code = l.formation_code AND fs.slot_no = lp.slot_no
JOIN   app_users me           ON me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
                             AND me.status = 'ACTIVE'
WHERE  me.role_code = 'ADMIN'
   OR (me.role_code = 'COACH' AND l.team_id = me.team_id);

COMMENT ON TABLE v_app_lineup_players IS 'Players of the lineups the signed-in user may see, with slot and current status';

-- ---------------------------------------------------------------------
-- Grants: the app only
-- ---------------------------------------------------------------------
GRANT SELECT ON v_app_formations     TO tis_app_role;
GRANT SELECT ON v_app_lineups        TO tis_app_role;
GRANT SELECT ON v_app_lineup_players TO tis_app_role;

SELECT object_name, status FROM user_objects
WHERE  object_type = 'VIEW' AND object_name IN ('V_APP_FORMATIONS', 'V_APP_LINEUPS', 'V_APP_LINEUP_PLAYERS')
ORDER  BY object_name;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  table_name IN ('V_APP_FORMATIONS', 'V_APP_LINEUPS', 'V_APP_LINEUP_PLAYERS') ORDER BY table_name, grantee;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_lineup_app_views.sql ===
