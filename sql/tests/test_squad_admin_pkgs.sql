-- =====================================================================
-- Tactical Intelligence System
-- Tests for TIS_SQUAD_PKG and TIS_ADMIN_PKG (Task 4.2)
--
-- Each call runs as a simulated signed-in app user
-- (DBMS_SESSION.SET_IDENTIFIER), exactly like the app after login.
-- Test clubs, players, users, a test match and the live rule change are
-- ROLLED BACK; the identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_squad_admin_pkgs.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase4/test_squad_admin_pkgs.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team_a NUMBER;  v_team_b NUMBER;
  v_p1     NUMBER;  v_p2     NUMBER;  v_p3 NUMBER;
  v_match  NUMBER;  v_other_match NUMBER;
  v_injury NUMBER;
  v_tmp    NUMBER;
  v_txt    VARCHAR2(100);
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE run_as(p_user VARCHAR2) IS
  BEGIN
    IF p_user IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER; ELSE DBMS_SESSION.SET_IDENTIFIER(p_user); END IF;
  END;

  -- p_call: a PL/SQL statement, e.g. 'tis_admin_pkg.set_business_rule(''X'', 1)' (functions: result ignored)
  PROCEDURE expect_ok(p_test VARCHAR2, p_user VARCHAR2, p_call VARCHAR2) IS
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN x := ' || p_call || '; END;';
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || 'done');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'REFUSED: ' || SUBSTR(SQLERRM, 1, 110));
  END;

  PROCEDURE expect_ok_proc(p_test VARCHAR2, p_user VARCHAR2, p_call VARCHAR2) IS
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE 'BEGIN ' || p_call || '; END;';
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || 'done');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'REFUSED: ' || SUBSTR(SQLERRM, 1, 110));
  END;

  PROCEDURE expect_error(p_test VARCHAR2, p_user VARCHAR2, p_code PLS_INTEGER, p_call VARCHAR2,
                         p_is_proc BOOLEAN DEFAULT FALSE) IS
  BEGIN
    run_as(p_user);
    IF p_is_proc THEN
      EXECUTE IMMEDIATE 'BEGIN ' || p_call || '; END;';
    ELSE
      EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN x := ' || p_call || '; END;';
    END IF;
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

  FUNCTION status_of(p_player NUMBER) RETURN VARCHAR2 IS
    v players.status%TYPE;
  BEGIN
    SELECT status INTO v FROM players WHERE player_id = p_player;
    RETURN v;
  END;

  FUNCTION injury_call(p_player NUMBER, p_type VARCHAR2, p_start VARCHAR2, p_return VARCHAR2 DEFAULT 'NULL') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'tis_squad_pkg.record_injury(' || p_player || ', ' || p_type || ', ' || p_start || ', ' || p_return || ')';
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== TIS_SQUAD_PKG / TIS_ADMIN_PKG tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures (TEST labels, negative source ids, rolled back) -------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_team_b;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-1, 'TEST PLAYER A1', v_team_a) RETURNING player_id INTO v_p1;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-2, 'TEST PLAYER B1', v_team_b) RETURNING player_id INTO v_p2;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-3, 'TEST PLAYER A2', v_team_a) RETURNING player_id INTO v_p3;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_a', 'TEST', 'COACH', c_hash, v_team_a);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_b', 'TEST', 'COACH', c_hash, v_team_b);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id, status)
  VALUES ('t_coach_off', 'TEST', 'COACH', c_hash, v_team_a, 'INACTIVE');
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_scout', 'TEST', 'SCOUT', c_hash);
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);
  INSERT INTO competitions (fd_code, competition_name, country) VALUES ('ZZTEST', 'TEST', 'TEST') RETURNING competition_id INTO v_tmp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100) RETURNING season_id INTO v_match;
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
  VALUES (v_tmp, v_match, DATE '2099-01-01', v_team_a, v_team_b, 1, 0, 'H') RETURNING match_id INTO v_match;
  INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played) VALUES (v_match, v_p1, v_team_a, 90);
  SELECT MAX(match_id) INTO v_other_match FROM matches WHERE match_id <> v_match;   -- a real match p1 never played

  -- ---- Injuries --------------------------------------------------------
  expect_ok('coach records injury for own player',      't_coach_a', injury_call(v_p1, '''TEST hamstring''', 'TRUNC(SYSDATE) - 3', 'TRUNC(SYSDATE) + 14'));
  expect_value('player is now INJURED',                  status_of(v_p1), 'INJURED');
  expect_error('second open injury, same player',       't_coach_a', -20003, injury_call(v_p1, '''TEST knee''', 'TRUNC(SYSDATE)'));
  expect_error('coach of ANOTHER club',                  't_coach_b', -20002, injury_call(v_p3, '''TEST knee''', 'TRUNC(SYSDATE)'));
  expect_error('scout cannot record injuries',           't_scout',   -20002, injury_call(v_p3, '''TEST knee''', 'TRUNC(SYSDATE)'));
  expect_error('INACTIVE coach (Rule 1)',                't_coach_off', -20001, injury_call(v_p3, '''TEST knee''', 'TRUNC(SYSDATE)'));
  expect_error('expected return before start',           't_coach_a', -20003, injury_call(v_p3, '''TEST knee''', 'TRUNC(SYSDATE)', 'TRUNC(SYSDATE) - 1'));
  expect_error('start date in the future',               't_coach_a', -20003, injury_call(v_p3, '''TEST knee''', 'TRUNC(SYSDATE) + 1'));
  expect_error('unknown player',                         't_coach_a', -20003, injury_call(-999, '''TEST knee''', 'TRUNC(SYSDATE)'));
  expect_error('injury type missing',                    't_coach_a', -20003, injury_call(v_p3, 'NULL', 'TRUNC(SYSDATE)'));

  SELECT injury_id INTO v_injury FROM injuries WHERE player_id = v_p1 AND end_date IS NULL;
  expect_error('closing before the start date',          't_coach_a', -20003,
               'tis_squad_pkg.close_injury(' || v_injury || ', TRUNC(SYSDATE) - 10)', TRUE);
  expect_ok_proc('coach closes the injury',              't_coach_a', 'tis_squad_pkg.close_injury(' || v_injury || ', TRUNC(SYSDATE))');
  expect_value('player is AVAILABLE again',              status_of(v_p1), 'AVAILABLE');
  expect_error('closing it twice',                       't_coach_a', -20003,
               'tis_squad_pkg.close_injury(' || v_injury || ', TRUNC(SYSDATE))', TRUE);

  -- ---- Fitness ---------------------------------------------------------
  expect_ok('fitness 85 for own player',                 't_coach_a', 'tis_squad_pkg.record_fitness(' || v_p1 || ', TRUNC(SYSDATE), 85)');
  expect_error('fitness 101',                            't_coach_a', -20003, 'tis_squad_pkg.record_fitness(' || v_p3 || ', TRUNC(SYSDATE), 101)');
  expect_error('fitness 72.5 (not a whole number)',      't_coach_a', -20003, 'tis_squad_pkg.record_fitness(' || v_p3 || ', TRUNC(SYSDATE), 72.5)');
  expect_error('second assessment the same day',         't_coach_a', -20003, 'tis_squad_pkg.record_fitness(' || v_p1 || ', TRUNC(SYSDATE), 80)');
  expect_error('scout cannot record fitness',            't_scout',   -20002, 'tis_squad_pkg.record_fitness(' || v_p1 || ', TRUNC(SYSDATE) - 1, 80)');

  -- ---- Scout reports ---------------------------------------------------
  expect_ok('scout grades a player who played',          't_scout',   'tis_squad_pkg.submit_scout_report(' || v_p1 || ', ' || v_match || ', 7)');
  expect_error('grade 11',                               't_scout',   -20003, 'tis_squad_pkg.submit_scout_report(' || v_p2 || ', ' || v_match || ', 11)');
  expect_error('player did not play in that match',      't_scout',   -20003, 'tis_squad_pkg.submit_scout_report(' || v_p1 || ', ' || v_other_match || ', 6)');
  expect_error('same scout, player and match twice',     't_scout',   -20003, 'tis_squad_pkg.submit_scout_report(' || v_p1 || ', ' || v_match || ', 8)');
  expect_error('coach cannot submit scout reports',      't_coach_a', -20002, 'tis_squad_pkg.submit_scout_report(' || v_p1 || ', ' || v_match || ', 8)');

  -- ---- Live business-rule change (requirement 13) ------------------------
  expect_ok('admin: yellow-card limit 5 -> 3',           't_admin',   'tis_admin_pkg.set_business_rule(''YELLOW_CARD_LIMIT'', 3)');
  SELECT rule_value INTO v_tmp FROM business_rules WHERE rule_code = 'YELLOW_CARD_LIMIT';
  SELECT u.username INTO v_txt FROM business_rules b JOIN app_users u ON u.user_id = b.updated_by
  WHERE  b.rule_code = 'YELLOW_CARD_LIMIT';
  expect_value('new value stored, with who changed it',  v_tmp || ' by ' || v_txt, '3 by t_admin');
  expect_error('limit 0 (below the safe range)',         't_admin',   -20003, 'tis_admin_pkg.set_business_rule(''YELLOW_CARD_LIMIT'', 0)');
  expect_error('limit 4.5 (not a whole number)',         't_admin',   -20003, 'tis_admin_pkg.set_business_rule(''YELLOW_CARD_LIMIT'', 4.5)');
  expect_error('unknown rule',                           't_admin',   -20003, 'tis_admin_pkg.set_business_rule(''NO_SUCH_RULE'', 1)');
  expect_error('coach cannot change rules',              't_coach_a', -20002, 'tis_admin_pkg.set_business_rule(''YELLOW_CARD_LIMIT'', 4)');

  run_as(NULL);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test data rolled back, identifier cleared. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind (and the rule is back to 5)
SELECT (SELECT rule_value FROM business_rules WHERE rule_code = 'YELLOW_CARD_LIMIT') AS yellow_limit,
       (SELECT COUNT(*) FROM injuries)            AS injuries,
       (SELECT COUNT(*) FROM fitness_assessments) AS fitness,
       (SELECT COUNT(*) FROM scout_reports)       AS scout_reports,
       (SELECT COUNT(*) FROM app_users)           AS app_users,
       (SELECT COUNT(*) FROM players WHERE tm_player_id < 0) AS test_players
FROM   dual;

SPOOL OFF
