-- =====================================================================
-- Tactical Intelligence System
-- Tests for TIS_LINEUP_PKG (Rule 5: ORA-20004) - Task 4.3
--
-- Builds a test squad (1 goalkeeper, 11 outfield players, 1 extra, one
-- INJURED and one SUSPENDED player), an upcoming (SCHEDULED) match and a
-- played match, then exercises every lineup rule as signed-in users.
-- Everything is ROLLED BACK; the identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_lineup_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase4/test_lineup_pkg.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  v_out        t_ids;                       -- outfield players o(1) .. o(11)
  v_team_a     NUMBER;  v_team_b NUMBER;
  v_gk         NUMBER;  v_extra  NUMBER;  v_injured NUMBER;  v_suspended NUMBER;  v_rival NUMBER;
  v_comp       NUMBER;  v_season NUMBER;
  v_upcoming   NUMBER;  v_played NUMBER;  v_real_match NUMBER;
  v_l1         NUMBER;  v_l2     NUMBER;  v_l3 NUMBER;
  v_txt        VARCHAR2(30);
  v_cnt        NUMBER;
  v_pass       PLS_INTEGER := 0;
  v_fail       PLS_INTEGER := 0;

  PROCEDURE run_as(p_user VARCHAR2) IS
  BEGIN
    IF p_user IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER; ELSE DBMS_SESSION.SET_IDENTIFIER(p_user); END IF;
  END;

  -- p_call: a PL/SQL statement (procedure call, or 'x := function(...)')
  PROCEDURE expect_ok(p_test VARCHAR2, p_user VARCHAR2, p_call VARCHAR2) IS
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN ' || p_call || '; END;';
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || 'done');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'REFUSED: ' || SUBSTR(SQLERRM, 1, 110));
  END;

  PROCEDURE expect_error(p_test VARCHAR2, p_user VARCHAR2, p_code PLS_INTEGER, p_call VARCHAR2) IS
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN ' || p_call || '; END;';
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'ACCEPTED (should be ORA' || p_code || ')');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || SUBSTR(SQLERRM, 1, 130));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'expected ORA' || p_code || ', got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'expected ' || p_expected || ', got ' || NVL(p_actual, 'NULL'));
    END IF;
  END;

  FUNCTION add_call(p_lineup NUMBER, p_player NUMBER, p_slot VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'tis_lineup_pkg.add_player(' || p_lineup || ', ' || p_player || ', ' || p_slot || ')';
  END;

  FUNCTION new_player(p_tm NUMBER, p_name VARCHAR2, p_position VARCHAR2, p_team NUMBER) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO players (tm_player_id, full_name, position, current_team_id)
    VALUES (p_tm, p_name, p_position, p_team) RETURNING player_id INTO v_id;
    RETURN v_id;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== TIS_LINEUP_PKG tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures (TEST labels, negative source ids, rolled back) -------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_team_b;
  v_gk := new_player(-1, 'TEST GOALKEEPER', 'GOALKEEPER', v_team_a);
  FOR i IN 1 .. 11 LOOP
    v_out(i) := new_player(-100 - i, 'TEST OUTFIELD ' || i,
                           CASE WHEN i <= 4 THEN 'DEFENDER' WHEN i <= 8 THEN 'MIDFIELD' ELSE 'ATTACK' END, v_team_a);
  END LOOP;
  v_extra     := new_player(-2, 'TEST EXTRA',     'MIDFIELD', v_team_a);
  v_injured   := new_player(-3, 'TEST INJURED',   'ATTACK',   v_team_a);
  v_suspended := new_player(-4, 'TEST SUSPENDED', 'DEFENDER', v_team_a);
  v_rival     := new_player(-5, 'TEST RIVAL',     'ATTACK',   v_team_b);
  UPDATE players SET status = 'SUSPENDED' WHERE player_id = v_suspended;   -- (suspensions come from the Phase 6 trigger)

  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_a', 'TEST', 'COACH', c_hash, v_team_a);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_b', 'TEST', 'COACH', c_hash, v_team_b);
  INSERT INTO app_users (username, full_name, role_code, password_hash)          VALUES ('t_scout',   'TEST', 'SCOUT', c_hash);

  INSERT INTO competitions (fd_code, competition_name, country) VALUES ('ZZTEST', 'TEST', 'TEST') RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100) RETURNING season_id INTO v_season;
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, match_status)
  VALUES (v_comp, v_season, DATE '2099-06-01', v_team_a, v_team_b, 'SCHEDULED') RETURNING match_id INTO v_upcoming;
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
  VALUES (v_comp, v_season, DATE '2099-01-01', v_team_b, v_team_a, 0, 1, 'A') RETURNING match_id INTO v_played;
  SELECT MAX(match_id) INTO v_real_match FROM matches WHERE competition_id <> v_comp;

  run_as('t_coach_a');                       -- the coach records a real injury through the API
  v_l1 := tis_squad_pkg.record_injury(v_injured, 'TEST muscle', TRUNC(SYSDATE));

  -- ---- Creating lineups --------------------------------------------------
  expect_ok('coach creates a practice draft (no match)',  't_coach_a', 'x := tis_lineup_pkg.create_lineup(''4-2-3-1'')');
  SELECT MAX(lineup_id) INTO v_l1 FROM lineups WHERE team_id = v_team_a;
  expect_error('scout cannot create lineups',             't_scout',   -20002, 'x := tis_lineup_pkg.create_lineup(''4-2-3-1'')');
  expect_error('unknown formation',                       't_coach_a', -20003, 'x := tis_lineup_pkg.create_lineup(''2-2-6'')');
  expect_error('match the club does not play in',         't_coach_a', -20003,
               'x := tis_lineup_pkg.create_lineup(''4-2-3-1'', ' || v_real_match || ')');
  expect_error('match already PLAYED',                    't_coach_a', -20003,
               'x := tis_lineup_pkg.create_lineup(''4-2-3-1'', ' || v_played || ')');
  expect_ok('lineup for the upcoming match',              't_coach_a',
            'x := tis_lineup_pkg.create_lineup(''4-2-3-1'', ' || v_upcoming || ')');
  SELECT MAX(lineup_id) INTO v_l2 FROM lineups WHERE team_id = v_team_a;

  -- ---- Adding players (Rule 5) -------------------------------------------
  expect_ok('goalkeeper in slot 1',                       't_coach_a', add_call(v_l2, v_gk, '1'));
  expect_error('INJURED player (Rule 5)',                 't_coach_a', -20004, add_call(v_l2, v_injured, '2'));
  expect_error('SUSPENDED player (Rule 5)',               't_coach_a', -20004, add_call(v_l2, v_suspended, '2'));
  expect_error('INJURED player on the bench too',         't_coach_a', -20004, add_call(v_l2, v_injured, 'NULL'));
  expect_error('player of another club',                  't_coach_a', -20002, add_call(v_l2, v_rival, '2'));
  expect_error('other club''s coach edits this lineup',   't_coach_b', -20002, add_call(v_l2, v_rival, '2'));
  expect_error('slot already taken',                      't_coach_a', -20003, add_call(v_l2, v_out(1), '1'));
  expect_error('slot 12 does not exist',                  't_coach_a', -20003, add_call(v_l2, v_out(1), '12'));
  expect_ok('substitute on the bench',                    't_coach_a', add_call(v_l2, v_extra, 'NULL'));
  expect_error('same player twice',                       't_coach_a', -20003, add_call(v_l2, v_extra, '2'));
  expect_error('confirm with 1 starter',                  't_coach_a', -20003, 'tis_lineup_pkg.confirm_lineup(' || v_l2 || ')');

  run_as('t_coach_a');
  FOR i IN 2 .. 11 LOOP
    tis_lineup_pkg.add_player(v_l2, v_out(i - 1), i);         -- outfield players 1..10 in slots 2..11
  END LOOP;
  SELECT COUNT(*) INTO v_cnt FROM lineup_players WHERE lineup_id = v_l2 AND is_starter = 'Y';
  expect_value('XI filled: starters in the lineup',       TO_CHAR(v_cnt), '11');

  -- ---- Confirming --------------------------------------------------------
  expect_error('confirm a practice draft (no match)',     't_coach_a', -20003, 'tis_lineup_pkg.confirm_lineup(' || v_l1 || ')');

  run_as('t_coach_a');
  tis_lineup_pkg.remove_player(v_l2, v_gk);                   -- outfield player in the goalkeeper slot
  tis_lineup_pkg.add_player(v_l2, v_out(11), 1);
  expect_error('outfield player in the goalkeeper slot',  't_coach_a', -20003, 'tis_lineup_pkg.confirm_lineup(' || v_l2 || ')');
  run_as('t_coach_a');
  tis_lineup_pkg.remove_player(v_l2, v_out(11));
  tis_lineup_pkg.add_player(v_l2, v_gk, 1);

  run_as('t_coach_a');                                        -- a starter gets injured AFTER being picked
  v_l3 := tis_squad_pkg.record_injury(v_out(1), 'TEST late knock', TRUNC(SYSDATE));
  expect_error('starter injured after being picked',      't_coach_a', -20004, 'tis_lineup_pkg.confirm_lineup(' || v_l2 || ')');
  expect_ok('remove the injured starter',                 't_coach_a', 'tis_lineup_pkg.remove_player(' || v_l2 || ', ' || v_out(1) || ')');
  expect_ok('replace them with a fit player',             't_coach_a', 'tis_lineup_pkg.remove_player(' || v_l2 || ', ' || v_extra || ')');
  expect_ok('  (the former substitute takes slot 2)',     't_coach_a', add_call(v_l2, v_extra, '2'));
  expect_ok('confirm the lineup',                         't_coach_a', 'tis_lineup_pkg.confirm_lineup(' || v_l2 || ')');
  SELECT status INTO v_txt FROM lineups WHERE lineup_id = v_l2;
  expect_value('lineup status',                           v_txt, 'CONFIRMED');
  expect_error('change a CONFIRMED lineup',               't_coach_a', -20003, add_call(v_l2, v_out(11), 'NULL'));
  expect_error('remove from a CONFIRMED lineup',          't_coach_a', -20003, 'tis_lineup_pkg.remove_player(' || v_l2 || ', ' || v_gk || ')');

  -- a second complete lineup for the same match cannot also be confirmed
  run_as('t_coach_a');
  v_l3 := tis_lineup_pkg.create_lineup('4-2-3-1', v_upcoming);
  tis_lineup_pkg.add_player(v_l3, v_gk, 1);
  FOR i IN 2 .. 11 LOOP
    tis_lineup_pkg.add_player(v_l3, v_out(i), i);             -- outfield players 2..11 (player 1 is injured)
  END LOOP;
  expect_error('second CONFIRMED lineup, same match',     't_coach_a', -20003, 'tis_lineup_pkg.confirm_lineup(' || v_l3 || ')');

  run_as(NULL);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test data rolled back, identifier cleared. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind
SELECT (SELECT COUNT(*) FROM lineups)                         AS lineups,
       (SELECT COUNT(*) FROM lineup_players)                  AS lineup_players,
       (SELECT COUNT(*) FROM injuries)                        AS injuries,
       (SELECT COUNT(*) FROM players WHERE tm_player_id < 0)  AS test_players,
       (SELECT COUNT(*) FROM app_users)                       AS app_users
FROM   dual;

SPOOL OFF
