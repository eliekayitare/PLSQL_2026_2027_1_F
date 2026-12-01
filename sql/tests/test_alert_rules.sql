-- =====================================================================
-- Tactical Intelligence System
-- Tests for Rule 6 alerts (TIS_ALERTS_PKG and its triggers)
--
-- Matches and appearances are inserted DIRECTLY, with RECENT dates, so
-- the triggers react as they will to new real data. Everything is
-- ROLLED BACK; the identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_alert_rules.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase6/test_alert_rules.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER;
  v_comp NUMBER; v_season NUMBER;
  v_p NUMBER; v_old_p NUMBER;
  v_streak_alert NUMBER; v_work_alert NUMBER;
  v_n NUMBER;
  v_match NUMBER;
  v_txt VARCHAR2(600);
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 54) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 54) || 'expected ' || p_expected || ', got ' || NVL(p_actual, 'NULL'));
    END IF;
  END;

  PROCEDURE expect_error(p_test VARCHAR2, p_user VARCHAR2, p_code PLS_INTEGER, p_call VARCHAR2) IS
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(p_user);
    EXECUTE IMMEDIATE 'BEGIN ' || p_call || '; END;';
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 54) || 'ACCEPTED (should be ORA' || p_code || ')');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 54) || SUBSTR(SQLERRM, 1, 120));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 54) || 'expected ORA' || p_code || ', got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  -- home team p_loser loses 0-1 to p_winner, p_days_ago days ago
  PROCEDURE lose(p_loser NUMBER, p_winner NUMBER, p_days_ago NUMBER) IS
  BEGIN
    INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
    VALUES (v_comp, v_season, TRUNC(SYSDATE) - p_days_ago, p_loser, p_winner, 0, 1, 'A');
  END;

  FUNCTION play(p_home NUMBER, p_away NUMBER, p_days_ago NUMBER) RETURN NUMBER IS   -- home win
    v NUMBER;
  BEGIN
    INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
    VALUES (v_comp, v_season, TRUNC(SYSDATE) - p_days_ago, p_home, p_away, 2, 0, 'H') RETURNING match_id INTO v;
    RETURN v;
  END;

  FUNCTION open_alerts(p_type VARCHAR2, p_team NUMBER, p_player NUMBER) RETURN VARCHAR2 IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM alerts
    WHERE  alert_type = p_type AND status = 'OPEN'
    AND    (p_team IS NULL OR team_id = p_team) AND (p_player IS NULL OR player_id = p_player);
    RETURN TO_CHAR(v);
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Rule 6 alert tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_b;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM C', 'TEST') RETURNING team_id INTO v_c;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM D', 'TEST') RETURNING team_id INTO v_d;
  INSERT INTO competitions (fd_code, competition_name, country) VALUES ('ZZTEST', 'TEST', 'TEST') RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100) RETURNING season_id INTO v_season;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-1, 'TEST BUSY PLAYER', v_a) RETURNING player_id INTO v_p;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-2, 'TEST OLD PLAYER', v_c) RETURNING player_id INTO v_old_p;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_a', 'TEST', 'COACH', c_hash, v_a);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_b', 'TEST', 'COACH', c_hash, v_b);
  INSERT INTO app_users (username, full_name, role_code, password_hash)          VALUES ('t_scout',   'TEST', 'SCOUT', c_hash);

  -- ---- Losing streak (LOSING_STREAK_ALERT = 3) ------------------------------
  lose(v_a, v_b, 30);
  lose(v_a, v_b, 25);
  expect_value('2 losses in a row: no alert',                 open_alerts('LOSING_STREAK', v_a, NULL), '0');
  lose(v_a, v_b, 20);
  expect_value('3rd loss: LOSING_STREAK alert by the trigger',  open_alerts('LOSING_STREAK', v_a, NULL), '1');
  SELECT alert_id, message INTO v_streak_alert, v_txt FROM alerts WHERE alert_type = 'LOSING_STREAK' AND team_id = v_a;
  expect_value('message explains it',
               CASE WHEN v_txt LIKE 'TEST TEAM A has lost its last 3 matches%' THEN 'yes' ELSE v_txt END, 'yes');
  lose(v_a, v_b, 15);
  expect_value('4th loss: still ONE open alert, no duplicate',  open_alerts('LOSING_STREAK', v_a, NULL), '1');
  expect_value('the winning team gets no alert',                open_alerts('LOSING_STREAK', v_b, NULL), '0');

  lose(v_c, v_b, 800);  lose(v_c, v_b, 790);  lose(v_c, v_b, 780);
  expect_value('3 losses two years ago: no CURRENT alert',      open_alerts('LOSING_STREAK', v_c, NULL), '0');

  UPDATE business_rules SET rule_value = 2 WHERE rule_code = 'LOSING_STREAK_ALERT';
  lose(v_d, v_b, 12);  lose(v_d, v_b, 11);
  expect_value('limit changed live to 2: alert after 2 losses', open_alerts('LOSING_STREAK', v_d, NULL), '1');
  UPDATE business_rules SET rule_value = 3 WHERE rule_code = 'LOSING_STREAK_ALERT';

  -- ---- Acknowledging (ACKNOWLEDGE_ALERT, own club only) -----------------------
  expect_error('scout cannot acknowledge',        't_scout',   -20002, 'tis_alerts_pkg.acknowledge_alert(' || v_streak_alert || ')');
  expect_error('coach of another club cannot',    't_coach_b', -20002, 'tis_alerts_pkg.acknowledge_alert(' || v_streak_alert || ')');
  DBMS_SESSION.SET_IDENTIFIER('t_coach_a');
  tis_alerts_pkg.acknowledge_alert(v_streak_alert);
  SELECT a.status || ' by ' || u.username INTO v_txt
  FROM   alerts a JOIN app_users u ON u.user_id = a.acknowledged_by WHERE a.alert_id = v_streak_alert;
  expect_value('own coach acknowledges it',                     v_txt, 'ACKNOWLEDGED by t_coach_a');
  expect_error('acknowledging twice',             't_coach_a', -20003, 'tis_alerts_pkg.acknowledge_alert(' || v_streak_alert || ')');
  lose(v_a, v_b, 13);
  expect_value('another loss after acknowledging: new alert',   open_alerts('LOSING_STREAK', v_a, NULL), '1');

  -- ---- Workload (WORKLOAD_MAX_MINUTES 270 in WORKLOAD_WINDOW_DAYS 7) -----------
  -- (play() is a LOCAL function: call it in PL/SQL first - a local function
  --  cannot be used inside a SQL statement, PLS-00231)
  FOR i IN 1 .. 3 LOOP                                   -- 3 x 90 = 270 minutes: not more than the limit
    v_match := play(v_a, v_b, 8 - 2 * i);                -- 6, 4 and 2 days ago
    INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played)
    VALUES (v_match, v_p, v_a, 90);
  END LOOP;
  expect_value('270 minutes in 7 days: no alert',               open_alerts('WORKLOAD', NULL, v_p), '0');
  v_match := play(v_a, v_b, 0);
  INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played)
  VALUES (v_match, v_p, v_a, 90);
  expect_value('4th match: 360 minutes -> WORKLOAD alert',      open_alerts('WORKLOAD', NULL, v_p), '1');
  SELECT alert_id, severity || ': ' || message INTO v_work_alert, v_txt FROM alerts WHERE alert_type = 'WORKLOAD' AND player_id = v_p;
  expect_value('severity CRITICAL (more than 20% over)',
               CASE WHEN v_txt LIKE 'CRITICAL: TEST BUSY PLAYER played 360 minutes in 4 matches%' THEN 'yes' ELSE v_txt END, 'yes');
  expect_value('the wins ended team A''s streak: no new alert', open_alerts('LOSING_STREAK', v_a, NULL), '1');

  FOR i IN 1 .. 4 LOOP                                   -- 4 x 90 minutes, but two years ago
    v_match := play(v_c, v_b, 800 + i);
    INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played)
    VALUES (v_match, v_old_p, v_c, 90);
  END LOOP;
  expect_value('360 minutes two years ago: no CURRENT alert',   open_alerts('WORKLOAD', NULL, v_old_p), '0');
  expect_error('coach of another club cannot acknowledge workload', 't_coach_b', -20002,
               'tis_alerts_pkg.acknowledge_alert(' || v_work_alert || ')');

  -- ---- The nightly evaluation adds no duplicates ------------------------------
  SELECT COUNT(*) INTO v_n FROM alerts WHERE team_id IN (v_a, v_b, v_c, v_d) OR player_id IN (v_p, v_old_p);
  tis_alerts_pkg.evaluate_all;
  SELECT COUNT(*) - v_n INTO v_n FROM alerts WHERE team_id IN (v_a, v_b, v_c, v_d) OR player_id IN (v_p, v_old_p);
  expect_value('evaluate_all: no duplicate test alerts',        TO_CHAR(v_n), '0');

  DBMS_SESSION.CLEAR_IDENTIFIER;
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

SELECT (SELECT rule_value FROM business_rules WHERE rule_code = 'LOSING_STREAK_ALERT') AS streak_limit,
       (SELECT COUNT(*) FROM alerts)                         AS alerts,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST')   AS test_teams,
       NVL(SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'), '(none)') AS identifier
FROM   dual;

SPOOL OFF
