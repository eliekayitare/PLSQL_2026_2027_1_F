-- =====================================================================
-- Tactical Intelligence System
-- Tests for the Lineups page views (Task 11.5)
--
-- Each check reads a view as a simulated signed-in app user
-- (DBMS_SESSION.SET_IDENTIFIER), exactly like the app after login. Only
-- the test clubs are counted, so real lineups never change the result.
-- Test clubs, players, users and lineups are ROLLED BACK; the identifier
-- is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_lineup_app_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase11/test_lineup_app_views.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team_a NUMBER;  v_team_b NUMBER;
  v_gk_a   NUMBER;  v_cf_a   NUMBER;  v_sub_a NUMBER;  v_gk_b NUMBER;
  v_coach_a NUMBER; v_coach_b NUMBER;
  v_lu_a   NUMBER;  v_lu_b   NUMBER;
  v_txt    VARCHAR2(400);
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE run_as(p_user VARCHAR2) IS
  BEGIN
    IF p_user IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER; ELSE DBMS_SESSION.SET_IDENTIFIER(p_user); END IF;
  END;

  -- what p_user sees of the TEST clubs in p_view: p_col values, or 'none'
  FUNCTION seen(p_view VARCHAR2, p_col VARCHAR2, p_user VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(400);
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE
      'SELECT NVL(LISTAGG(' || p_col || ', '', '') WITHIN GROUP (ORDER BY ' || p_col || '), ''none'') FROM '
      || p_view || ' WHERE team_id IN (:a, :b)' INTO v USING v_team_a, v_team_b;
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
  DBMS_OUTPUT.PUT_LINE('=== Lineups page views tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures (TEST labels, negative source ids, rolled back) -------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_team_b;
  INSERT INTO players (tm_player_id, full_name, position, current_team_id)
  VALUES (-1, 'TEST KEEPER A', 'GOALKEEPER', v_team_a) RETURNING player_id INTO v_gk_a;
  INSERT INTO players (tm_player_id, full_name, position, current_team_id)
  VALUES (-2, 'TEST STRIKER A', 'ATTACK', v_team_a) RETURNING player_id INTO v_cf_a;
  INSERT INTO players (tm_player_id, full_name, position, current_team_id)
  VALUES (-3, 'TEST SUB A', 'MIDFIELD', v_team_a) RETURNING player_id INTO v_sub_a;
  INSERT INTO players (tm_player_id, full_name, position, current_team_id)
  VALUES (-4, 'TEST KEEPER B', 'GOALKEEPER', v_team_b) RETURNING player_id INTO v_gk_b;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
  VALUES ('t_coach_a', 'TEST', 'COACH', c_hash, v_team_a) RETURNING user_id INTO v_coach_a;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
  VALUES ('t_coach_b', 'TEST', 'COACH', c_hash, v_team_b) RETURNING user_id INTO v_coach_b;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id, status)
  VALUES ('t_coach_off', 'TEST', 'COACH', c_hash, v_team_a, 'INACTIVE');
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_scout', 'TEST', 'SCOUT', c_hash);
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);

  -- club A: a 4-4-2 draft with a keeper (slot 1), a striker (slot 10) and a substitute
  INSERT INTO lineups (team_id, formation_code, created_by) VALUES (v_team_a, '4-4-2', v_coach_a) RETURNING lineup_id INTO v_lu_a;
  INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES (v_lu_a, v_gk_a, 'Y', 1);
  INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES (v_lu_a, v_cf_a, 'Y', 10);
  INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES (v_lu_a, v_sub_a, 'N', NULL);
  -- club B: a 5-4-1 draft with its keeper
  INSERT INTO lineups (team_id, formation_code, created_by) VALUES (v_team_b, '5-4-1', v_coach_b) RETURNING lineup_id INTO v_lu_b;
  INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES (v_lu_b, v_gk_b, 'Y', 1);

  -- ---- Lineups ------------------------------------------------------------
  expect_value('lineups: nobody signed in sees nothing',   seen('v_app_lineups', 'team_name', NULL),          'none');
  expect_value('lineups: coach A sees only club A',        seen('v_app_lineups', 'team_name', 't_coach_a'),   'TEST TEAM A');
  expect_value('lineups: coach B sees only club B',        seen('v_app_lineups', 'team_name', 't_coach_b'),   'TEST TEAM B');
  expect_value('lineups: INACTIVE coach sees nothing',     seen('v_app_lineups', 'team_name', 't_coach_off'), 'none');
  expect_value('lineups: scout sees nothing',              seen('v_app_lineups', 'team_name', 't_scout'),     'none');
  expect_value('lineups: admin sees every club',           seen('v_app_lineups', 'team_name', 't_admin'),     'TEST TEAM A, TEST TEAM B');

  run_as('t_coach_a');
  SELECT formation_code || ' ' || status || ', ' || starters || ' starters + ' || substitutes || ' sub'
  INTO   v_txt FROM v_app_lineups WHERE lineup_id = v_lu_a;
  expect_value('starters and substitutes are counted',     v_txt, '4-4-2 DRAFT, 2 starters + 1 sub');

  -- ---- Lineup players -------------------------------------------------------
  expect_value('players: coach A sees only club A',        seen('v_app_lineup_players', 'full_name', 't_coach_a'),
               'TEST KEEPER A, TEST STRIKER A, TEST SUB A');
  expect_value('players: scout sees nothing',              seen('v_app_lineup_players', 'full_name', 't_scout'), 'none');
  expect_value('players: admin sees both clubs',           seen('v_app_lineup_players', 'full_name', 't_admin'),
               'TEST KEEPER A, TEST KEEPER B, TEST STRIKER A, TEST SUB A');

  run_as('t_coach_a');
  SELECT LISTAGG(full_name || '=' || NVL(slot_label, 'bench'), ', ') WITHIN GROUP (ORDER BY full_name)
  INTO   v_txt FROM v_app_lineup_players WHERE lineup_id = v_lu_a;
  expect_value('each starter shows the slot they fill',    v_txt, 'TEST KEEPER A=GK, TEST STRIKER A=CF, TEST SUB A=bench');

  UPDATE players SET status = 'INJURED' WHERE player_id = v_cf_a;       -- injured after being picked
  SELECT player_status INTO v_txt FROM v_app_lineup_players WHERE player_id = v_cf_a;
  expect_value('a player injured after being picked shows', v_txt, 'INJURED');

  -- ---- Formations (reference data, visible without signing in) -------------
  run_as(NULL);
  SELECT COUNT(DISTINCT formation_code) || ' formations, ' || COUNT(*) || ' slots, '
         || SUM(CASE WHEN slot_no = 1 AND slot_label = 'GK' THEN 1 ELSE 0 END) || ' with GK in slot 1'
  INTO   v_txt FROM v_app_formations;
  expect_value('formations: 11 x 11 slots, keeper first',  v_txt, '11 formations, 121 slots, 11 with GK in slot 1');

  -- ---- Grants: app only -------------------------------------------------------
  SELECT LISTAGG(table_name || ':' || grantee, ', ') WITHIN GROUP (ORDER BY table_name)
  INTO   v_txt FROM user_tab_privs_made
  WHERE  table_name IN ('V_APP_FORMATIONS', 'V_APP_LINEUPS', 'V_APP_LINEUP_PLAYERS');
  expect_value('the three views are granted to the app only', v_txt,
               'V_APP_FORMATIONS:TIS_APP_ROLE, V_APP_LINEUPS:TIS_APP_ROLE, V_APP_LINEUP_PLAYERS:TIS_APP_ROLE');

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
