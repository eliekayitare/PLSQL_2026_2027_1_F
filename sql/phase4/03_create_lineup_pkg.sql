-- =====================================================================
-- Tactical Intelligence System
-- Phase 4 / Task 4.3 : TIS_LINEUP_PKG - the Starting XI (Rule 5, ORA-20004)
--
--   create_lineup   COACH: a DRAFT lineup for the coach's club in a formation,
--                   optionally for a SCHEDULED match the club plays
--   add_player      put a player in a slot (1-11) or on the bench (NULL);
--                   ORA-20004 if the player is SUSPENDED or INJURED (Rule 5)
--   remove_player   take a player out of a DRAFT lineup
--   confirm_lineup  final checks, then CONFIRMED:
--                     * for a SCHEDULED match the club plays
--                     * exactly 11 starters, every formation slot filled
--                     * the goalkeeper slot holds a GOALKEEPER
--                     * availability RE-CHECKED now (ORA-20004): a player
--                       injured after being picked cannot slip through
--
-- Rule 5 is checked here (clear message for the coach); Phase 6 adds a
-- trigger on LINEUP_PLAYERS so that no other code path can bypass it.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase4/03_create_lineup_pkg.sql
--     SQL> @sql/tests/test_lineup_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A16
COLUMN object_type FORMAT A13
COLUMN table_name  FORMAT A18
COLUMN grantee     FORMAT A14
COLUMN privilege   FORMAT A10

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase4/phase4_step03_lineup_pkg.txt

CREATE OR REPLACE PACKAGE tis_lineup_pkg AUTHID DEFINER AS

  e_player_unavailable EXCEPTION;  PRAGMA EXCEPTION_INIT(e_player_unavailable, -20004);

  FUNCTION create_lineup(p_formation_code IN VARCHAR2,
                         p_match_id       IN NUMBER   DEFAULT NULL,
                         p_notes          IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;

  -- p_slot_no 1-11 = starter in that formation slot; NULL = substitute
  PROCEDURE add_player(p_lineup_id IN NUMBER, p_player_id IN NUMBER, p_slot_no IN NUMBER DEFAULT NULL);

  PROCEDURE remove_player(p_lineup_id IN NUMBER, p_player_id IN NUMBER);

  PROCEDURE confirm_lineup(p_lineup_id IN NUMBER);

END tis_lineup_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_lineup_pkg AS

  -- The coach's club (a COACH always has one: CK_APP_USERS_COACH_TEAM)
  FUNCTION coach_team(p_user_id IN NUMBER) RETURN NUMBER IS
    v_team app_users.team_id%TYPE;
  BEGIN
    SELECT team_id INTO v_team FROM app_users WHERE user_id = p_user_id;
    RETURN v_team;
  END coach_team;

  -- ORA-20003 if the match is unknown/already played, ORA-20003 if the club does not play in it
  PROCEDURE check_match(p_match_id IN NUMBER, p_team_id IN NUMBER) IS
    v_home   matches.home_team_id%TYPE;
    v_away   matches.away_team_id%TYPE;
    v_status matches.match_status%TYPE;
  BEGIN
    SELECT home_team_id, away_team_id, match_status INTO v_home, v_away, v_status
    FROM   matches WHERE match_id = p_match_id;
    IF p_team_id NOT IN (v_home, v_away) THEN
      tis_security_pkg.raise_error(20003, 'your club does not play in match ' || p_match_id);
    END IF;
    IF v_status <> 'SCHEDULED' THEN
      tis_security_pkg.raise_error(20003, 'match ' || p_match_id || ' is already ' || v_status
                                          || '; a lineup is for an upcoming match');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      tis_security_pkg.raise_error(20003, 'match ' || NVL(TO_CHAR(p_match_id), 'NULL') || ' does not exist');
  END check_match;

  -- Locks the lineup; ORA-20003 if unknown or already CONFIRMED,
  -- ORA-20002 if it belongs to another club. Returns its formation.
  FUNCTION lock_draft(p_lineup_id IN NUMBER, p_team_id IN NUMBER) RETURN VARCHAR2 IS
    v_team      lineups.team_id%TYPE;
    v_status    lineups.status%TYPE;
    v_formation lineups.formation_code%TYPE;
  BEGIN
    SELECT team_id, status, formation_code INTO v_team, v_status, v_formation
    FROM   lineups WHERE lineup_id = p_lineup_id FOR UPDATE;
    IF v_team <> p_team_id THEN
      tis_security_pkg.raise_error(20002, 'lineup ' || p_lineup_id || ' belongs to another club');
    END IF;
    IF v_status <> 'DRAFT' THEN
      tis_security_pkg.raise_error(20003, 'lineup ' || p_lineup_id || ' is already CONFIRMED and cannot change');
    END IF;
    RETURN v_formation;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      tis_security_pkg.raise_error(20003, 'lineup ' || NVL(TO_CHAR(p_lineup_id), 'NULL') || ' does not exist');
  END lock_draft;

  -- Rule 5: ORA-20004 if the player is SUSPENDED or INJURED
  PROCEDURE check_available(p_player_id IN NUMBER) IS
    v_status players.status%TYPE;
    v_name   players.full_name%TYPE;
  BEGIN
    SELECT status, full_name INTO v_status, v_name FROM players WHERE player_id = p_player_id;
    IF v_status IN ('SUSPENDED', 'INJURED') THEN
      tis_security_pkg.raise_error(20004, v_name || ' (player ' || p_player_id || ') is ' || v_status);
    END IF;
  END check_available;

  FUNCTION create_lineup(p_formation_code IN VARCHAR2,
                         p_match_id       IN NUMBER   DEFAULT NULL,
                         p_notes          IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    v_user_id NUMBER := tis_security_pkg.authorize('EDIT_LINEUP');
    v_team    NUMBER := coach_team(v_user_id);
    v_n       NUMBER;
    v_id      lineups.lineup_id%TYPE;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM formations WHERE formation_code = p_formation_code;
    IF v_n = 0 THEN
      tis_security_pkg.raise_error(20003, 'unknown formation "' || p_formation_code || '"');
    END IF;
    IF p_match_id IS NOT NULL THEN
      check_match(p_match_id, v_team);
    END IF;

    INSERT INTO lineups (team_id, match_id, formation_code, status, notes, created_by)
    VALUES (v_team, p_match_id, p_formation_code, 'DRAFT', SUBSTR(p_notes, 1, 500), v_user_id)
    RETURNING lineup_id INTO v_id;
    RETURN v_id;
  END create_lineup;

  PROCEDURE add_player(p_lineup_id IN NUMBER, p_player_id IN NUMBER, p_slot_no IN NUMBER DEFAULT NULL) IS
    v_user_id     NUMBER := tis_security_pkg.authorize('EDIT_LINEUP');
    v_team        NUMBER := coach_team(v_user_id);
    v_formation   lineups.formation_code%TYPE := lock_draft(p_lineup_id, v_team);
    v_player_team players.current_team_id%TYPE;
    v_n           NUMBER;
  BEGIN
    BEGIN
      SELECT current_team_id INTO v_player_team FROM players WHERE player_id = p_player_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        tis_security_pkg.raise_error(20003, 'player ' || NVL(TO_CHAR(p_player_id), 'NULL') || ' does not exist');
    END;
    IF v_player_team IS NULL OR v_player_team <> v_team THEN
      tis_security_pkg.raise_error(20002, 'player ' || p_player_id || ' is not in the squad of your club');
    END IF;

    check_available(p_player_id);                                   -- Rule 5: ORA-20004

    SELECT COUNT(*) INTO v_n FROM lineup_players WHERE lineup_id = p_lineup_id AND player_id = p_player_id;
    IF v_n > 0 THEN
      tis_security_pkg.raise_error(20003, 'player ' || p_player_id || ' is already in lineup ' || p_lineup_id);
    END IF;
    IF p_slot_no IS NOT NULL THEN
      SELECT COUNT(*) INTO v_n FROM formation_slots
      WHERE  formation_code = v_formation AND slot_no = p_slot_no;
      IF v_n = 0 THEN
        tis_security_pkg.raise_error(20003, 'formation ' || v_formation || ' has no slot ' || p_slot_no || ' (slots 1-11)');
      END IF;
      SELECT COUNT(*) INTO v_n FROM lineup_players WHERE lineup_id = p_lineup_id AND slot_no = p_slot_no;
      IF v_n > 0 THEN
        tis_security_pkg.raise_error(20003, 'slot ' || p_slot_no || ' is already taken; remove that player first');
      END IF;
    END IF;

    INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no)
    VALUES (p_lineup_id, p_player_id, CASE WHEN p_slot_no IS NULL THEN 'N' ELSE 'Y' END, p_slot_no);
  END add_player;

  PROCEDURE remove_player(p_lineup_id IN NUMBER, p_player_id IN NUMBER) IS
    v_user_id   NUMBER := tis_security_pkg.authorize('EDIT_LINEUP');
    v_team      NUMBER := coach_team(v_user_id);
    v_formation lineups.formation_code%TYPE := lock_draft(p_lineup_id, v_team);
  BEGIN
    DELETE FROM lineup_players WHERE lineup_id = p_lineup_id AND player_id = p_player_id;
    IF SQL%ROWCOUNT = 0 THEN
      tis_security_pkg.raise_error(20003, 'player ' || p_player_id || ' is not in lineup ' || p_lineup_id);
    END IF;
  END remove_player;

  PROCEDURE confirm_lineup(p_lineup_id IN NUMBER) IS
    v_user_id   NUMBER := tis_security_pkg.authorize('EDIT_LINEUP');
    v_team      NUMBER := coach_team(v_user_id);
    v_formation lineups.formation_code%TYPE := lock_draft(p_lineup_id, v_team);
    v_match     lineups.match_id%TYPE;
    v_starters  NUMBER;
    v_bad_gk    NUMBER;
  BEGIN
    SELECT match_id INTO v_match FROM lineups WHERE lineup_id = p_lineup_id;
    IF v_match IS NULL THEN
      tis_security_pkg.raise_error(20003, 'a lineup can only be confirmed for a match; this one is a practice draft');
    END IF;
    check_match(v_match, v_team);

    SELECT COUNT(*) INTO v_starters FROM lineup_players WHERE lineup_id = p_lineup_id AND is_starter = 'Y';
    IF v_starters <> 11 THEN
      tis_security_pkg.raise_error(20003, 'a confirmed lineup needs exactly 11 starters (has ' || v_starters || ')');
    END IF;

    SELECT COUNT(*) INTO v_bad_gk
    FROM   formation_slots fs
    JOIN   lineup_players lp ON lp.lineup_id = p_lineup_id AND lp.slot_no = fs.slot_no
    JOIN   players p         ON p.player_id = lp.player_id
    WHERE  fs.formation_code = v_formation AND fs.sub_position = 'Goalkeeper'
    AND    NVL(p.position, 'X') <> 'GOALKEEPER';
    IF v_bad_gk > 0 THEN
      tis_security_pkg.raise_error(20003, 'the goalkeeper slot must hold a GOALKEEPER');
    END IF;

    -- Rule 5 again, NOW: status may have changed since the player was picked
    FOR p IN (SELECT lp.player_id FROM lineup_players lp WHERE lp.lineup_id = p_lineup_id) LOOP
      check_available(p.player_id);
    END LOOP;

    UPDATE lineups SET status = 'CONFIRMED', confirmed_at = SYSTIMESTAMP WHERE lineup_id = p_lineup_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN       -- UX_LINEUPS_ONE_CONFIRMED
      tis_security_pkg.raise_error(20003, 'your club already has a CONFIRMED lineup for match ' || v_match);
  END confirm_lineup;

END tis_lineup_pkg;
/

SHOW ERRORS PACKAGE tis_lineup_pkg
SHOW ERRORS PACKAGE BODY tis_lineup_pkg

GRANT EXECUTE ON tis_lineup_pkg TO tis_app_role;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'TIS_LINEUP_PKG' ORDER BY object_type;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  grantee = 'TIS_APP_ROLE' AND privilege = 'EXECUTE' ORDER BY table_name;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_lineup_pkg.sql ===
