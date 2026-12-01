-- =====================================================================
-- Tactical Intelligence System
-- Tests for the Phase 6 discipline triggers (Rule 4, Rule 5)
--
-- Rows are inserted DIRECTLY into the tables (no package), so what reacts
-- is the triggers - exactly what must hold for any code path.
-- Everything is ROLLED BACK.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_discipline_triggers.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase6/test_discipline_triggers.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  m        t_ids;                                  -- matches M1..M5 (team A home)
  v_a      NUMBER;  v_b NUMBER;  v_comp NUMBER;  v_season NUMBER;  v_coach NUMBER;
  v_py     NUMBER;  v_pr NUMBER;  v_p2y NUMBER;  v_plive NUMBER;  v_pcalm NUMBER;
  v_lineup NUMBER;  v_m6 NUMBER;
  v_n      NUMBER;
  v_txt    VARCHAR2(600);
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 56) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 56) || 'expected ' || p_expected || ', got ' || NVL(p_actual, 'NULL'));
    END IF;
  END;

  PROCEDURE expect_error(p_test VARCHAR2, p_code PLS_INTEGER, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 56) || 'ACCEPTED (should be ORA' || p_code || ')');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 56) || SUBSTR(SQLERRM, 1, 120));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 56) || 'expected ORA' || p_code || ', got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  FUNCTION status_of(p_player NUMBER) RETURN VARCHAR2 IS
    v players.status%TYPE;
  BEGIN
    SELECT status INTO v FROM players WHERE player_id = p_player;
    RETURN v;
  END;

  FUNCTION bans(p_player NUMBER) RETURN VARCHAR2 IS
    v VARCHAR2(200);
  BEGIN
    SELECT NVL(LISTAGG(reason || ':' || status || ':' || matches_served || '/' || matches_banned, ' ')
               WITHIN GROUP (ORDER BY suspension_id), 'none')
    INTO   v FROM suspensions WHERE player_id = p_player;
    RETURN v;
  END;

  PROCEDURE appear(p_player NUMBER, p_match NUMBER, p_yellow NUMBER, p_red NUMBER) IS
  BEGIN
    INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played, yellow_cards, red_cards)
    VALUES (p_match, p_player, v_a, 90, p_yellow, p_red);
  END;

  FUNCTION new_player(p_tm NUMBER, p_name VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    INSERT INTO players (tm_player_id, full_name, position, current_team_id)
    VALUES (p_tm, p_name, 'MIDFIELD', v_a) RETURNING player_id INTO v;
    RETURN v;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Discipline trigger tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures --------------------------------------------------------------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_b;
  INSERT INTO competitions (fd_code, competition_name, country) VALUES ('ZZTEST', 'TEST', 'TEST') RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100) RETURNING season_id INTO v_season;
  FOR i IN 1 .. 5 LOOP
    INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
    VALUES (v_comp, v_season, DATE '2099-01-01' + 7 * (i - 1), v_a, v_b, 1, 0, 'H') RETURNING match_id INTO m(i);
  END LOOP;
  v_py    := new_player(-1, 'TEST YELLOWS');
  v_pr    := new_player(-2, 'TEST RED');
  v_p2y   := new_player(-3, 'TEST SECOND YELLOW');
  v_plive := new_player(-4, 'TEST LIVE RULE');
  v_pcalm := new_player(-5, 'TEST NO CARDS');
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
  VALUES ('t_coach', 'TEST', 'COACH', c_hash, v_a) RETURNING user_id INTO v_coach;
  INSERT INTO lineups (team_id, formation_code, created_by) VALUES (v_a, '4-2-3-1', v_coach) RETURNING lineup_id INTO v_lineup;

  -- ---- Rule 4: yellow accumulation -------------------------------------------
  FOR i IN 1 .. 4 LOOP
    appear(v_py, m(i), 1, 0);
  END LOOP;
  expect_value('4 yellow cards: no ban yet',                        bans(v_py), 'none');
  expect_value('4 yellow cards: still AVAILABLE',                   status_of(v_py), 'AVAILABLE');
  appear(v_py, m(5), 1, 0);
  expect_value('5th yellow card: ban created by the trigger',       bans(v_py), 'YELLOW_LIMIT:ACTIVE:0/1');
  expect_value('5th yellow card: player SUSPENDED',                 status_of(v_py), 'SUSPENDED');
  SELECT MAX(message) INTO v_txt FROM alerts WHERE player_id = v_py AND alert_type = 'SUSPENSION';
  expect_value('a SUSPENSION alert explains it',
               CASE WHEN v_txt LIKE '%reached 5 yellow cards%' THEN 'yes' ELSE NVL(v_txt, 'no alert') END, 'yes');

  -- ---- Rule 5 by trigger: even a DIRECT insert is refused ----------------------
  expect_error('direct INSERT of a SUSPENDED player into a lineup', -20004,
    'INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES ('
    || v_lineup || ', ' || v_py || ', ''Y'', 1)');

  -- ---- Sending-offs -------------------------------------------------------------
  appear(v_pr, m(1), 0, 1);
  expect_value('straight red card: RED_CARD ban',                   bans(v_pr), 'RED_CARD:ACTIVE:0/1');
  appear(v_p2y, m(2), 2, 0);
  expect_value('two yellows in one match: sent off, RED_CARD ban',  bans(v_p2y), 'RED_CARD:ACTIVE:0/1');
  SELECT MAX(message) INTO v_txt FROM alerts WHERE player_id = v_p2y;
  expect_value('the alert says "second yellow card"',
               CASE WHEN v_txt LIKE '%second yellow card%' THEN 'yes' ELSE NVL(v_txt, 'no alert') END, 'yes');
  appear(v_pcalm, m(1), 0, 0);
  expect_value('appearance without cards: nothing happens',         bans(v_pcalm) || '/' || status_of(v_pcalm), 'none/AVAILABLE');

  -- ---- Idempotence: re-saving the same cards creates no second ban ------------
  UPDATE player_appearances SET yellow_cards = 1 WHERE player_id = v_py AND match_id = m(5);
  SELECT COUNT(*) INTO v_n FROM suspensions WHERE player_id = v_py;
  expect_value('updating the same appearance: still one ban',       TO_CHAR(v_n), '1');

  -- ---- Serving: the team plays its next match ----------------------------------
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
  VALUES (v_comp, v_season, DATE '2099-03-01', v_b, v_a, 0, 0, 'D') RETURNING match_id INTO v_m6;
  expect_value('next match played: 5-yellow ban SERVED',            bans(v_py), 'YELLOW_LIMIT:SERVED:1/1');
  expect_value('... and the player is AVAILABLE again',             status_of(v_py), 'AVAILABLE');
  expect_value('red-card ban also served',                          bans(v_pr), 'RED_CARD:SERVED:1/1');
  BEGIN
    INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES (v_lineup, v_py, 'Y', 1);
    v_txt := 'inserted';
  EXCEPTION
    WHEN OTHERS THEN v_txt := SUBSTR(SQLERRM, 1, 100);
  END;
  expect_value('the same direct lineup insert now works',           v_txt, 'inserted');

  -- ---- Precedence: injured AND suspended -> INJURED until the injury closes ----
  appear(v_plive, m(3), 0, 1);                                       -- red card on 15 Jan
  -- a 5-match ban: team A has played only 3 matches since (22 Jan, 29 Jan, 1 Mar), so it stays ACTIVE
  UPDATE suspensions SET matches_banned = 5 WHERE player_id = v_plive;
  tis_discipline_pkg.serve_active_suspensions;
  INSERT INTO injuries (player_id, injury_type, start_date, recorded_by) VALUES (v_plive, 'TEST', TRUNC(SYSDATE), v_coach);
  tis_squad_pkg.refresh_player_status(v_plive);
  expect_value('injured and suspended: status INJURED',             status_of(v_plive), 'INJURED');
  UPDATE injuries SET end_date = TRUNC(SYSDATE) WHERE player_id = v_plive;
  tis_squad_pkg.refresh_player_status(v_plive);
  expect_value('injury closed, ban still active: SUSPENDED',        status_of(v_plive), 'SUSPENDED');

  -- ---- Live rule change: YELLOW_CARD_LIMIT 5 -> 2 -------------------------------
  UPDATE business_rules SET rule_value = 2 WHERE rule_code = 'YELLOW_CARD_LIMIT';
  appear(v_pcalm, m(2), 1, 0);
  expect_value('limit 2: first yellow, no ban',                     bans(v_pcalm), 'none');
  appear(v_pcalm, m(3), 1, 0);
  expect_value('limit 2: second yellow -> ban (rule read live)',    bans(v_pcalm), 'YELLOW_LIMIT:ACTIVE:0/1');

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind and the rule is back to 5
SELECT (SELECT rule_value FROM business_rules WHERE rule_code = 'YELLOW_CARD_LIMIT') AS yellow_limit,
       (SELECT COUNT(*) FROM suspensions)  AS suspensions,
       (SELECT COUNT(*) FROM alerts)       AS alerts,
       (SELECT COUNT(*) FROM players WHERE tm_player_id < 0) AS test_players
FROM   dual;

SPOOL OFF
