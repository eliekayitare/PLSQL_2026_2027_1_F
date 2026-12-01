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

-- TIS_DISCIPLINE_PKG (source in its own file, shared with script 02)
@@tis_discipline_pkg.sql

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
