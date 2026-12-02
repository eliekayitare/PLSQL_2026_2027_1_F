-- =====================================================================
-- Tactical Intelligence System
-- Tests for the Squad page views (Task 11.3)
--
-- Each check reads a view as a simulated signed-in app user
-- (DBMS_SESSION.SET_IDENTIFIER), exactly like the app after login, and
-- lists which TEST players that user can see. Only the test clubs are
-- counted, so real rows never change the result. Test clubs, players,
-- users, injuries, fitness tests and reports are ROLLED BACK; the
-- identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_squad_app_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase11/test_squad_app_views.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team_a NUMBER;  v_team_b NUMBER;
  v_a1     NUMBER;  v_b1     NUMBER;
  v_comp   NUMBER;  v_season NUMBER;  v_match NUMBER;
  v_scout  NUMBER;  v_scout2 NUMBER;  v_coach_a NUMBER;
  v_txt    VARCHAR2(400);
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE run_as(p_user VARCHAR2) IS
  BEGIN
    IF p_user IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER; ELSE DBMS_SESSION.SET_IDENTIFIER(p_user); END IF;
  END;

  -- the TEST players whose rows p_user sees in p_view ('none' if nothing)
  FUNCTION seen(p_view VARCHAR2, p_user VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(400);
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE
      'SELECT NVL(LISTAGG(full_name, '', '') WITHIN GROUP (ORDER BY full_name), ''none'') FROM ' || p_view
      || ' WHERE team_id IN (:a, :b)' INTO v USING v_team_a, v_team_b;
    RETURN v;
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
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Squad page views tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures (TEST labels, negative source ids, rolled back) -------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_team_b;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-1, 'TEST PLAYER A1', v_team_a) RETURNING player_id INTO v_a1;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-2, 'TEST PLAYER B1', v_team_b) RETURNING player_id INTO v_b1;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
  VALUES ('t_coach_a', 'TEST', 'COACH', c_hash, v_team_a) RETURNING user_id INTO v_coach_a;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_b', 'TEST', 'COACH', c_hash, v_team_b);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id, status)
  VALUES ('t_coach_off', 'TEST', 'COACH', c_hash, v_team_a, 'INACTIVE');
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_scout', 'TEST', 'SCOUT', c_hash) RETURNING user_id INTO v_scout;
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_scout2', 'TEST', 'SCOUT', c_hash) RETURNING user_id INTO v_scout2;
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);

  INSERT INTO competitions (fd_code, competition_name, country) VALUES ('ZZTEST', 'TEST', 'TEST') RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100) RETURNING season_id INTO v_season;
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
  VALUES (v_comp, v_season, DATE '2099-01-01', v_team_a, v_team_b, 2, 1, 'H') RETURNING match_id INTO v_match;
  INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played, goals) VALUES (v_match, v_a1, v_team_a, 90, 1);
  INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played) VALUES (v_match, v_b1, v_team_b, 75);

  -- one injury and one fitness test per club, one report per scout
  INSERT INTO injuries (player_id, injury_type, start_date, recorded_by) VALUES (v_a1, 'TEST hamstring', TRUNC(SYSDATE) - 3, v_coach_a);
  INSERT INTO injuries (player_id, injury_type, start_date, end_date, recorded_by)
  VALUES (v_b1, 'TEST knee', TRUNC(SYSDATE) - 20, TRUNC(SYSDATE) - 5, v_coach_a);
  INSERT INTO fitness_assessments (player_id, assessment_date, fitness_score, recorded_by) VALUES (v_a1, TRUNC(SYSDATE), 80, v_coach_a);
  INSERT INTO fitness_assessments (player_id, assessment_date, fitness_score, recorded_by) VALUES (v_b1, TRUNC(SYSDATE), 65, v_coach_a);
  INSERT INTO scout_reports (player_id, match_id, scout_id, grade) VALUES (v_a1, v_match, v_scout, 8);
  INSERT INTO scout_reports (player_id, match_id, scout_id, grade) VALUES (v_b1, v_match, v_scout2, 6);

  -- ---- Injuries (medical) ---------------------------------------------
  expect_value('injuries: nobody signed in sees nothing',  seen('v_app_injuries', NULL),          'none');
  expect_value('injuries: coach A sees only club A',       seen('v_app_injuries', 't_coach_a'),   'TEST PLAYER A1');
  expect_value('injuries: coach B sees only club B',       seen('v_app_injuries', 't_coach_b'),   'TEST PLAYER B1');
  expect_value('injuries: INACTIVE coach sees nothing',    seen('v_app_injuries', 't_coach_off'), 'none');
  expect_value('injuries: scout sees no medical data',     seen('v_app_injuries', 't_scout'),     'none');
  expect_value('injuries: admin sees every club',          seen('v_app_injuries', 't_admin'),     'TEST PLAYER A1, TEST PLAYER B1');
  expect_value('injuries: unknown user sees nothing',      seen('v_app_injuries', 'no_such_user'), 'none');

  run_as('t_admin');
  SELECT LISTAGG(full_name || '=' || injury_status || '/' || days_out, ', ') WITHIN GROUP (ORDER BY full_name)
  INTO   v_txt FROM v_app_injuries WHERE team_id IN (v_team_a, v_team_b);
  expect_value('open/closed and days out are computed',    v_txt, 'TEST PLAYER A1=OPEN/3, TEST PLAYER B1=CLOSED/15');

  -- ---- Fitness (medical) ------------------------------------------------
  expect_value('fitness: coach A sees only club A',        seen('v_app_fitness', 't_coach_a'),   'TEST PLAYER A1');
  expect_value('fitness: scout sees no medical data',      seen('v_app_fitness', 't_scout'),     'none');
  expect_value('fitness: admin sees every club',           seen('v_app_fitness', 't_admin'),     'TEST PLAYER A1, TEST PLAYER B1');

  -- ---- Scout reports ------------------------------------------------------
  expect_value('reports: a scout sees only their own',     seen('v_app_scout_reports', 't_scout'),   'TEST PLAYER A1');
  expect_value('reports: the other scout, only theirs',    seen('v_app_scout_reports', 't_scout2'),  'TEST PLAYER B1');
  expect_value('reports: coach A sees those on club A',    seen('v_app_scout_reports', 't_coach_a'), 'TEST PLAYER A1');
  expect_value('reports: admin sees all',                  seen('v_app_scout_reports', 't_admin'),   'TEST PLAYER A1, TEST PLAYER B1');

  -- ---- Player matches (football facts) ----------------------------------
  run_as(NULL);
  SELECT LISTAGG(venue || ' v ' || opponent || ' ' || goals_for || '-' || goals_against || ', ' || minutes_played || ' min', '; ')
         WITHIN GROUP (ORDER BY player_id)
  INTO   v_txt FROM v_app_player_matches WHERE match_id = v_match;
  expect_value('matches: each side sees its own score',    v_txt, 'H v TEST TEAM B 2-1, 90 min; A v TEST TEAM A 1-2, 75 min');

  -- ---- Grants: app only, never the AI account ---------------------------
  SELECT LISTAGG(table_name || ':' || grantee, ', ') WITHIN GROUP (ORDER BY table_name)
  INTO   v_txt FROM user_tab_privs_made WHERE table_name LIKE 'V\_APP\_%' ESCAPE '\';
  expect_value('the four views are granted to the app only', v_txt,
               'V_APP_FITNESS:TIS_APP_ROLE, V_APP_INJURIES:TIS_APP_ROLE, V_APP_PLAYER_MATCHES:TIS_APP_ROLE, V_APP_SCOUT_REPORTS:TIS_APP_ROLE');

  run_as(NULL);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test data rolled back, identifier cleared. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind
SELECT (SELECT COUNT(*) FROM app_users WHERE username LIKE 't\_%' ESCAPE '\') AS test_users,
       (SELECT COUNT(*) FROM players WHERE tm_player_id < 0)                  AS test_players,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST')                   AS test_teams
FROM   dual;

SPOOL OFF
