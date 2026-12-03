-- =====================================================================
-- Tactical Intelligence System
-- Tests for the app's alert access and the live rule effect (Task 12.1)
--
-- Simulated signed-in users (DBMS_SESSION.SET_IDENTIFIER), as in the app.
-- Test clubs, players, users and alerts, the live rule change and the
-- alerts it raises are all ROLLED BACK; the identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_alerts_for_app.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase12/test_alerts_for_app.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team_a NUMBER;  v_team_b NUMBER;  v_p_b NUMBER;
  v_al_a   NUMBER;  v_al_b   NUMBER;
  v_n      NUMBER;  v_new3   NUMBER;  v_new2 NUMBER;
  v_txt    VARCHAR2(400);
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE run_as(p_user VARCHAR2) IS
  BEGIN
    IF p_user IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER; ELSE DBMS_SESSION.SET_IDENTIFIER(p_user); END IF;
  END;

  FUNCTION seen(p_user VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(400);
  BEGIN
    run_as(p_user);
    SELECT NVL(LISTAGG(team_name || ':' || alert_type, ', ') WITHIN GROUP (ORDER BY team_name), 'none')
    INTO   v FROM v_app_alerts WHERE team_id IN (v_team_a, v_team_b);
    RETURN v;
  END;

  -- the ORA code a call raises as p_user (0 = accepted)
  FUNCTION code_of(p_user VARCHAR2, p_block VARCHAR2) RETURN NUMBER IS
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE p_block;
    RETURN 0;
  EXCEPTION WHEN OTHERS THEN RETURN SQLCODE;
  END;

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
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Alerts for the app tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures (rolled back) -------------------------------------------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team_a;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_team_b;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-1, 'TEST PLAYER B1', v_team_b) RETURNING player_id INTO v_p_b;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_a', 'TEST', 'COACH', c_hash, v_team_a);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach_b', 'TEST', 'COACH', c_hash, v_team_b);
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_scout', 'TEST', 'SCOUT', c_hash);
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);
  -- a team alert for club A, a player alert for a player of club B
  INSERT INTO alerts (alert_type, severity, team_id, message)
  VALUES ('LOSING_STREAK', 'WARNING', v_team_a, 'TEST streak') RETURNING alert_id INTO v_al_a;
  INSERT INTO alerts (alert_type, severity, player_id, message)
  VALUES ('WORKLOAD', 'WARNING', v_p_b, 'TEST workload') RETURNING alert_id INTO v_al_b;

  -- ---- Who sees which alerts -------------------------------------------------
  expect_value('nobody signed in sees no alert',              seen(NULL),        'none');
  expect_value('coach A sees the team alert of club A',       seen('t_coach_a'), 'TEST TEAM A:LOSING_STREAK');
  expect_value('coach B sees the alert on their player',      seen('t_coach_b'), 'TEST TEAM B:WORKLOAD');
  expect_value('scout sees no alert',                         seen('t_scout'),   'none');
  expect_value('admin sees both',                             seen('t_admin'),   'TEST TEAM A:LOSING_STREAK, TEST TEAM B:WORKLOAD');

  -- ---- Acknowledge through the app package ------------------------------------
  expect_value('coach B acknowledges club A''s alert -> refused',
               code_of('t_coach_b', 'BEGIN tis_alert_app_pkg.acknowledge(' || v_al_a || '); END;'), '-20002');
  expect_value('coach A acknowledges it -> accepted',
               code_of('t_coach_a', 'BEGIN tis_alert_app_pkg.acknowledge(' || v_al_a || '); END;'), '0');
  run_as(NULL);
  SELECT a.status || ' by ' || u.username INTO v_txt
  FROM   alerts a JOIN app_users u ON u.user_id = a.acknowledged_by WHERE a.alert_id = v_al_a;
  expect_value('...recorded with who acknowledged it',        v_txt, 'ACKNOWLEDGED by t_coach_a');
  expect_value('acknowledge it twice -> refused',
               code_of('t_coach_a', 'BEGIN tis_alert_app_pkg.acknowledge(' || v_al_a || '); END;'), '-20003');

  -- ---- Evaluate now: admins only -------------------------------------------------
  expect_value('evaluate with nobody signed in -> refused',
               code_of(NULL, 'DECLARE n NUMBER; BEGIN n := tis_alert_app_pkg.evaluate_now; END;'), '-20002');
  expect_value('a coach evaluates -> refused',
               code_of('t_coach_a', 'DECLARE n NUMBER; BEGIN n := tis_alert_app_pkg.evaluate_now; END;'), '-20002');

  -- ---- The live rule change (requirement 13) -----------------------------------
  run_as('t_admin');
  v_n    := tis_alert_app_pkg.evaluate_now;                 -- catch up (e.g. the PC was off at 02:00)
  v_new3 := tis_alert_app_pkg.evaluate_now;                 -- same threshold again
  v_n    := tis_admin_pkg.set_business_rule('LOSING_STREAK_ALERT', 2);
  v_new2 := tis_alert_app_pkg.evaluate_now;                 -- the SAME code, the new threshold
  expect_value('evaluate twice, same limit -> nothing new',   TO_CHAR(v_new3), '0');
  expect_value('limit ' || v_n || ' -> 2: evaluate raises new alerts',
               CASE WHEN v_new2 > 0 THEN 'yes (' || v_new2 || ')' ELSE 'no' END, 'yes (' || v_new2 || ')');
  run_as(NULL);
  SELECT COUNT(*) INTO v_n FROM alerts
  WHERE  alert_type = 'LOSING_STREAK' AND created_at >= SYSTIMESTAMP - INTERVAL '5' MINUTE
  AND    message LIKE '%alert limit 2).';
  expect_value('the new alerts quote the new limit',          TO_CHAR(v_n), TO_CHAR(v_new2));

  -- ---- The app can no longer call the alert package directly ------------------
  SELECT LISTAGG(table_name || ':' || privilege, ', ') WITHIN GROUP (ORDER BY table_name)
  INTO   v_txt FROM user_tab_privs_made
  WHERE  grantee = 'TIS_APP_ROLE' AND table_name IN ('TIS_ALERTS_PKG', 'TIS_ALERT_APP_PKG', 'V_APP_ALERTS');
  expect_value('app: the wrapper and the view, not TIS_ALERTS_PKG', v_txt,
               'TIS_ALERT_APP_PKG:EXECUTE, V_APP_ALERTS:SELECT');

  run_as(NULL);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test data, rule change and new alerts rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind (and the rule is back)
SELECT (SELECT rule_value FROM business_rules WHERE rule_code = 'LOSING_STREAK_ALERT') AS streak_limit,
       (SELECT COUNT(*) FROM app_users WHERE username LIKE 't\_%' ESCAPE '\')       AS test_users,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST')                        AS test_teams
FROM   dual;

SPOOL OFF
