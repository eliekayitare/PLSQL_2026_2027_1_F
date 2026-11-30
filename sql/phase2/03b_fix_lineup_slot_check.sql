-- =====================================================================
-- Tactical Intelligence System
-- Phase 2 / Task 2.8b : Fix CK_LINEUP_PLAYERS_SLOT (found by the tests)
--
-- Bug: a starter with slot_no = NULL was ACCEPTED.
--   (is_starter = 'Y' AND NULL BETWEEN 1 AND 11)  -> UNKNOWN, not FALSE
--   A CHECK constraint only rejects a row when the condition is FALSE,
--   so UNKNOWN let the row through (SQL three-valued logic).
-- Fix: require slot_no IS NOT NULL explicitly for starters.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase2/03b_fix_lineup_slot_check.sql
--     SQL> @sql/tests/test_squad_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO ON
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN constraint_name FORMAT A30
COLUMN rule_text       FORMAT A90 WORD_WRAPPED

SPOOL docs/evidence/phase2/phase2_step08b_fix_lineup_slot_check.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- The table is empty, so replacing the constraint cannot affect data.
SELECT COUNT(*) AS lineup_player_rows FROM lineup_players;

ALTER TABLE lineup_players DROP CONSTRAINT ck_lineup_players_slot;

ALTER TABLE lineup_players ADD CONSTRAINT ck_lineup_players_slot CHECK (
     (is_starter = 'Y' AND slot_no IS NOT NULL AND slot_no BETWEEN 1 AND 11)
  OR (is_starter = 'N' AND slot_no IS NULL));

SELECT constraint_name, search_condition_vc AS rule_text, status, validated
FROM   user_constraints
WHERE  constraint_name = 'CK_LINEUP_PLAYERS_SLOT';

SPOOL OFF
PROMPT === Fix applied. Now run: @sql/tests/test_squad_tables.sql ===
