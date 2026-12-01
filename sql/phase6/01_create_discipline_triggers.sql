-- =====================================================================
-- Tactical Intelligence System
-- Phase 6 / Task 6.1 : Discipline triggers (Rule 4) and the Rule 5 trigger
--
--   TIS_DISCIPLINE_PKG
--     apply_card_rules(appearance)  Rule 4: creates the suspension(s) an
--                                   appearance causes; limits read LIVE from
--                                   BUSINESS_RULES
--     serve_active_suspensions      ACTIVE suspensions count the PLAYED
--                                   matches of the player's team after the
--                                   card; SERVED when the ban is complete
--   TRG_APPEARANCES_CARDS   (compound) PLAYER_APPEARANCES -> apply_card_rules
--   TRG_MATCHES_SERVE       (compound) MATCHES played     -> serve suspensions
--   TRG_LINEUP_PLAYERS_AVAILABLE      LINEUP_PLAYERS: ORA-20004 for a
--                                     SUSPENDED or INJURED player (Rule 5),
--                                     whatever code path tries the insert
--
-- Rule 4, as applied to the real data:
--   * a red card (RED_CARD_LIMIT reached in a match)            -> RED_CARD ban
--   * two yellows in one match (the source records a 2nd-yellow
--     sending-off as yellow_cards = 2, red_cards = 0)            -> RED_CARD ban
--     (as in the competition regulations, those two yellows do not also
--      count towards the season total)
--   * the season's yellow total reaches a multiple of
--     YELLOW_CARD_LIMIT (5, 10, ...)                             -> YELLOW_LIMIT ban
--
-- Why COMPOUND triggers: a row-level trigger may not read the table it is
-- defined on (ORA-04091 "table is mutating"). A compound trigger remembers
-- the affected rows (AFTER EACH ROW) and does the work once the statement
-- is complete (AFTER STATEMENT), when reading the table is allowed.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase6/01_create_discipline_triggers.sql
--     SQL> @sql/tests/test_discipline_triggers.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name  FORMAT A30
COLUMN object_type  FORMAT A13
COLUMN trigger_name FORMAT A30
COLUMN table_name   FORMAT A18
COLUMN trigger_type FORMAT A16
COLUMN event        FORMAT A28

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase6/phase6_step01_discipline_triggers.txt

-- =====================================================================
-- TIS_DISCIPLINE_PKG
-- =====================================================================
CREATE OR REPLACE PACKAGE tis_discipline_pkg AUTHID DEFINER AS

  -- Rule 4 for one appearance (idempotent: never creates the same ban twice)
  PROCEDURE apply_card_rules(p_appearance_id IN NUMBER);

  -- Recompute matches_served of every ACTIVE suspension (idempotent)
  PROCEDURE serve_active_suspensions;

END tis_discipline_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_discipline_pkg AS

  FUNCTION rule(p_code IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT rule_value INTO v FROM business_rules WHERE rule_code = p_code;
    RETURN v;
  END rule;

  -- one ban + its SUSPENSION alert (skipped if this appearance already caused it)
  PROCEDURE add_suspension(p_player_id IN NUMBER, p_appearance_id IN NUMBER, p_season_id IN NUMBER,
                           p_team_id IN NUMBER, p_match_id IN NUMBER,
                           p_reason IN VARCHAR2, p_banned IN NUMBER, p_message IN VARCHAR2) IS
    v_exists NUMBER;
    v_open   NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_exists FROM suspensions
    WHERE  appearance_id = p_appearance_id AND reason = p_reason;
    IF v_exists > 0 THEN
      RETURN;
    END IF;
    INSERT INTO suspensions (player_id, appearance_id, season_id, reason, matches_banned)
    VALUES (p_player_id, p_appearance_id, p_season_id, p_reason, p_banned);

    SELECT COUNT(*) INTO v_open FROM alerts
    WHERE  alert_type = 'SUSPENSION' AND player_id = p_player_id AND status = 'OPEN';
    IF v_open = 0 THEN                         -- one open SUSPENSION alert per player
      INSERT INTO alerts (alert_type, severity, team_id, player_id, match_id, message)
      VALUES ('SUSPENSION', 'WARNING', p_team_id, p_player_id, p_match_id, SUBSTR(p_message, 1, 500));
    END IF;
  END add_suspension;

  PROCEDURE apply_card_rules(p_appearance_id IN NUMBER) IS
    v_player    player_appearances.player_id%TYPE;
    v_team      player_appearances.team_id%TYPE;
    v_match     player_appearances.match_id%TYPE;
    v_yellow    player_appearances.yellow_cards%TYPE;
    v_red       player_appearances.red_cards%TYPE;
    v_date      matches.match_date%TYPE;
    v_season    matches.season_id%TYPE;
    v_name      players.full_name%TYPE;
    v_limit     NUMBER := rule('YELLOW_CARD_LIMIT');
    v_red_limit NUMBER := rule('RED_CARD_LIMIT');
    v_before    NUMBER;
    v_after     NUMBER;
  BEGIN
    SELECT a.player_id, a.team_id, a.match_id, a.yellow_cards, a.red_cards, m.match_date, m.season_id, p.full_name
    INTO   v_player, v_team, v_match, v_yellow, v_red, v_date, v_season, v_name
    FROM   player_appearances a
    JOIN   matches m ON m.match_id = a.match_id
    JOIN   players p ON p.player_id = a.player_id
    WHERE  a.appearance_id = p_appearance_id;

    -- sent off: a red card, or two yellows in the same match
    IF v_red >= v_red_limit OR v_yellow >= 2 THEN
      add_suspension(v_player, p_appearance_id, v_season, v_team, v_match, 'RED_CARD', rule('RED_BAN_MATCHES'),
        v_name || ' was sent off on ' || TO_CHAR(v_date, 'DD Mon YYYY')
        || CASE WHEN v_red >= v_red_limit THEN ' (red card)' ELSE ' (second yellow card)' END
        || ': suspended for ' || rule('RED_BAN_MATCHES') || ' match(es).');
    END IF;

    -- yellow accumulation in the season (a 2-yellow sending-off does not count)
    IF v_yellow = 1 THEN
      SELECT NVL(SUM(CASE WHEN a.yellow_cards = 1 THEN 1 ELSE 0 END), 0)
      INTO   v_before
      FROM   player_appearances a JOIN matches m ON m.match_id = a.match_id
      WHERE  a.player_id = v_player AND m.season_id = v_season
      AND   (m.match_date < v_date OR (m.match_date = v_date AND a.appearance_id < p_appearance_id));
      v_after := v_before + 1;
      IF TRUNC(v_after / v_limit) > TRUNC(v_before / v_limit) THEN
        add_suspension(v_player, p_appearance_id, v_season, v_team, v_match, 'YELLOW_LIMIT', rule('YELLOW_BAN_MATCHES'),
          v_name || ' reached ' || v_after || ' yellow cards this season on ' || TO_CHAR(v_date, 'DD Mon YYYY')
          || ' (limit ' || v_limit || '): suspended for ' || rule('YELLOW_BAN_MATCHES') || ' match(es).');
      END IF;
    END IF;

    tis_squad_pkg.refresh_player_status(v_player);
  END apply_card_rules;

  PROCEDURE serve_active_suspensions IS
  BEGIN
    -- served = PLAYED matches of the player's team (at the time of the card)
    --          after the match that caused the ban, capped at the ban length
    FOR s IN (SELECT s.suspension_id, s.player_id, s.matches_banned,
                     LEAST(s.matches_banned,
                           (SELECT COUNT(*) FROM matches m2
                            WHERE  m2.match_status = 'PLAYED'
                            AND    a.team_id IN (m2.home_team_id, m2.away_team_id)
                            AND    m2.match_date > m.match_date)) AS served
              FROM   suspensions s
              JOIN   player_appearances a ON a.appearance_id = s.appearance_id
              JOIN   matches m            ON m.match_id = a.match_id
              WHERE  s.status = 'ACTIVE') LOOP
      UPDATE suspensions
      SET    matches_served = s.served,
             status = CASE WHEN s.served = s.matches_banned THEN 'SERVED' ELSE 'ACTIVE' END
      WHERE  suspension_id = s.suspension_id;
      IF s.served = s.matches_banned THEN
        tis_squad_pkg.refresh_player_status(s.player_id);
      END IF;
    END LOOP;
  END serve_active_suspensions;

END tis_discipline_pkg;
/

SHOW ERRORS PACKAGE tis_discipline_pkg
SHOW ERRORS PACKAGE BODY tis_discipline_pkg

-- =====================================================================
-- Rule 4: cards -> suspensions (compound trigger)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_appearances_cards
FOR INSERT OR UPDATE OF yellow_cards, red_cards ON player_appearances
COMPOUND TRIGGER

  TYPE t_ids IS TABLE OF player_appearances.appearance_id%TYPE;
  g_ids t_ids := t_ids();

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.yellow_cards > 0 OR :NEW.red_cards > 0 THEN
      g_ids.EXTEND;
      g_ids(g_ids.LAST) := :NEW.appearance_id;     -- remember only: the table is mutating here
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    FOR i IN 1 .. g_ids.COUNT LOOP                 -- statement complete: reading is allowed
      tis_discipline_pkg.apply_card_rules(g_ids(i));
    END LOOP;
    g_ids.DELETE;
  END AFTER STATEMENT;

END trg_appearances_cards;
/

-- =====================================================================
-- Played matches serve suspensions (compound trigger)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_matches_serve
FOR INSERT OR UPDATE OF match_status ON matches
COMPOUND TRIGGER

  g_played BOOLEAN := FALSE;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.match_status = 'PLAYED' THEN
      g_played := TRUE;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    IF g_played THEN
      tis_discipline_pkg.serve_active_suspensions;   -- one set of updates per statement
      g_played := FALSE;
    END IF;
  END AFTER STATEMENT;

END trg_matches_serve;
/

-- =====================================================================
-- Rule 5: no SUSPENDED or INJURED player in any lineup (row trigger:
-- it reads PLAYERS, not LINEUP_PLAYERS, so no mutating-table problem)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_lineup_players_available
BEFORE INSERT OR UPDATE OF player_id ON lineup_players
FOR EACH ROW
DECLARE
  v_status players.status%TYPE;
  v_name   players.full_name%TYPE;
BEGIN
  SELECT status, full_name INTO v_status, v_name FROM players WHERE player_id = :NEW.player_id;
  IF v_status IN ('SUSPENDED', 'INJURED') THEN
    tis_security_pkg.raise_error(20004, v_name || ' (player ' || :NEW.player_id || ') is ' || v_status
                                        || ' [blocked by trigger TRG_LINEUP_PLAYERS_AVAILABLE]');
  END IF;
END;
/

SHOW ERRORS TRIGGER trg_appearances_cards
SHOW ERRORS TRIGGER trg_matches_serve
SHOW ERRORS TRIGGER trg_lineup_players_available

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('TIS_DISCIPLINE_PKG', 'TRG_APPEARANCES_CARDS', 'TRG_MATCHES_SERVE',
                       'TRG_LINEUP_PLAYERS_AVAILABLE')
ORDER  BY object_type, object_name;

SELECT trigger_name, table_name, trigger_type, triggering_event AS event, status
FROM   user_triggers ORDER BY trigger_name;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_discipline_triggers.sql ===
