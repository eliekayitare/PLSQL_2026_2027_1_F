-- =====================================================================
-- Tactical Intelligence System
-- Phase 6 / Task 6.2 : Apply Rule 4 to the real history (one-time)
--
-- The 149,751 Premier League appearances were loaded (Phase 3) BEFORE the
-- card trigger existed. This replays Rule 4 over them in date order
-- (same procedure the trigger uses), then counts each ban against the
-- team's following played matches, and recomputes player statuses.
-- Historical bans create NO alerts (a ban served in 2013 is not a
-- current warning); new events through the triggers still do.
--
-- Prediction (independent Python model of the same rules, staged data):
--   RED_CARD 635 + YELLOW_LIMIT 1,591 = 2,226 bans for 884 players
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase6/02_apply_card_rules_history.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A13
COLUMN reason      FORMAT A13
COLUMN status      FORMAT A10
COLUMN full_name   FORMAT A26
COLUMN season_label FORMAT A8

-- Guards BEFORE the spool: a second run changes nothing and keeps the evidence
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
  FOR c IN (SELECT 1 FROM suspensions WHERE ROWNUM = 1) LOOP
    RAISE_APPLICATION_ERROR(-20110, 'Suspensions already exist: the history was already applied. Nothing was changed.');
  END LOOP;
END;
/

SPOOL docs/evidence/phase6/phase6_step02_card_rules_history.txt
SET TIMING ON

PROMPT === 1. Recompile TIS_DISCIPLINE_PKG (history mode: no alerts) ===
@@tis_discipline_pkg.sql
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('TIS_DISCIPLINE_PKG', 'TRG_APPEARANCES_CARDS', 'TRG_MATCHES_SERVE')
ORDER  BY object_type, object_name;

PROMPT === 2. Replay Rule 4 over every carded appearance, in date order ===
DECLARE
  v_n NUMBER := 0;
BEGIN
  FOR a IN (SELECT pa.appearance_id
            FROM   player_appearances pa JOIN matches m ON m.match_id = pa.match_id
            WHERE  pa.yellow_cards > 0 OR pa.red_cards > 0
            ORDER  BY m.match_date, pa.appearance_id) LOOP
    tis_discipline_pkg.apply_card_rules(a.appearance_id, p_create_alert => FALSE);
    v_n := v_n + 1;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(v_n || ' carded appearances replayed');

  tis_discipline_pkg.serve_active_suspensions;      -- count the matches played since each ban
  DBMS_OUTPUT.PUT_LINE('bans counted against the following matches');
END;
/
COMMIT;
SET TIMING OFF

PROMPT === 3. Result vs prediction (RED_CARD 635, YELLOW_LIMIT 1591, 884 players) ===
SELECT reason, status, COUNT(*) AS bans, COUNT(DISTINCT player_id) AS players
FROM   suspensions GROUP BY ROLLUP (reason, status) ORDER BY reason, status;

SELECT COUNT(*) AS bans, COUNT(DISTINCT player_id) AS players_ever_banned FROM suspensions;

PROMPT --- player status now (bans still running would show SUSPENDED)
SELECT status, COUNT(*) AS players FROM players GROUP BY status ORDER BY status;

PROMPT --- no alerts were created for history
SELECT COUNT(*) AS alerts FROM alerts;

PROMPT --- most-suspended Premier League players since 2012/13
SELECT * FROM (
  SELECT p.full_name, COUNT(*) AS bans,
         SUM(CASE WHEN s.reason = 'RED_CARD' THEN 1 ELSE 0 END)     AS red_card_bans,
         SUM(CASE WHEN s.reason = 'YELLOW_LIMIT' THEN 1 ELSE 0 END) AS yellow_limit_bans
  FROM   suspensions s JOIN players p ON p.player_id = s.player_id
  GROUP  BY p.full_name ORDER BY bans DESC, p.full_name)
WHERE ROWNUM <= 5;

PROMPT --- yellow-limit bans per season
SELECT se.season_label, COUNT(*) AS yellow_limit_bans
FROM   suspensions s JOIN seasons se ON se.season_id = s.season_id
WHERE  s.reason = 'YELLOW_LIMIT'
GROUP  BY se.season_label, se.start_year ORDER BY se.start_year;

SPOOL OFF
PROMPT === Script finished ===
