-- =====================================================================
-- Tactical Intelligence System
-- Tests for the Admin page views (Task 11.9)
--
-- Each check counts the rows a simulated signed-in user sees
-- (DBMS_SESSION.SET_IDENTIFIER) and compares them with the true number
-- of rows in the table. Test users and the temporary permission are
-- ROLLED BACK; the identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_admin_app_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase11/test_admin_app_views.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team   NUMBER;
  v_txt    VARCHAR2(400);
  v_rules  NUMBER;  v_users NUMBER;  v_logins NUMBER;  v_runs NUMBER;  v_rejects NUMBER;
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE run_as(p_user VARCHAR2) IS
  BEGIN
    IF p_user IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER; ELSE DBMS_SESSION.SET_IDENTIFIER(p_user); END IF;
  END;

  FUNCTION n(p_view VARCHAR2, p_user VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    run_as(p_user);
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || p_view INTO v;
    RETURN v;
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
  DBMS_OUTPUT.PUT_LINE('=== Admin page views tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Fixtures (rolled back) -----------------------------------------
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team;
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);
  INSERT INTO app_users (username, full_name, role_code, password_hash, status)
  VALUES ('t_admin_off', 'TEST', 'ADMIN', c_hash, 'INACTIVE');
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach', 'TEST', 'COACH', c_hash, v_team);
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_scout', 'TEST', 'SCOUT', c_hash);

  -- the truth, read straight from the tables
  SELECT COUNT(*) INTO v_rules   FROM business_rules;
  SELECT COUNT(*) INTO v_users   FROM app_users;
  SELECT COUNT(*) INTO v_logins  FROM login_history;
  SELECT COUNT(*) INTO v_runs    FROM etl_runs;
  SELECT COUNT(*) INTO v_rejects FROM rejected_records;

  -- ---- Business rules: any signed-in, active user ------------------------
  expect_value('rules: nobody signed in sees none',          n('v_app_business_rules', NULL),          '0');
  expect_value('rules: a coach sees every rule',             n('v_app_business_rules', 't_coach'),     TO_CHAR(v_rules));
  expect_value('rules: an INACTIVE admin sees none',         n('v_app_business_rules', 't_admin_off'), '0');

  -- ---- Users (MANAGE_USERS) ------------------------------------------------
  expect_value('users: admin sees every account',            n('v_app_users', 't_admin'),     TO_CHAR(v_users));
  expect_value('users: coach sees none',                     n('v_app_users', 't_coach'),     '0');
  expect_value('users: scout sees none',                     n('v_app_users', 't_scout'),     '0');
  expect_value('users: INACTIVE admin sees none',            n('v_app_users', 't_admin_off'), '0');
  SELECT COUNT(*) INTO v_txt FROM user_tab_columns WHERE table_name = 'V_APP_USERS' AND column_name LIKE '%PASSWORD_HASH%';
  expect_value('users: the password hash is not in the view', v_txt, '0');

  -- ---- Login history (VIEW_AUDIT_LOG) ----------------------------------------
  expect_value('logins: admin sees every attempt',           n('v_app_login_history', 't_admin'), TO_CHAR(v_logins));
  expect_value('logins: coach sees none',                    n('v_app_login_history', 't_coach'), '0');

  -- ---- ETL runs (RUN_ETL) and rejected records (VIEW_REJECTED_RECORDS) --------
  expect_value('etl runs: admin sees every run',             n('v_app_etl_runs', 't_admin'), TO_CHAR(v_runs));
  expect_value('etl runs: scout sees none',                  n('v_app_etl_runs', 't_scout'), '0');
  run_as('t_admin');
  SELECT COUNT(*) INTO v_txt FROM v_app_etl_runs WHERE status = 'SUCCESS' AND balanced = 'N';
  expect_value('etl runs: every SUCCESS run is balanced',    v_txt, '0');
  expect_value('rejects: admin sees every rejected row',     n('v_app_rejected_records', 't_admin'), TO_CHAR(v_rejects));
  expect_value('rejects: coach sees none',                   n('v_app_rejected_records', 't_coach'), '0');

  -- ---- The views follow ROLE_PERMISSIONS, not role names ---------------------
  run_as(NULL);
  INSERT INTO role_permissions (role_code, action_code) VALUES ('COACH', 'MANAGE_USERS');
  expect_value('give COACH the MANAGE_USERS action -> sees users', n('v_app_users', 't_coach'), TO_CHAR(v_users));
  run_as(NULL);
  DELETE FROM role_permissions WHERE role_code = 'COACH' AND action_code = 'MANAGE_USERS';
  expect_value('take it away again -> sees none',            n('v_app_users', 't_coach'), '0');

  -- ---- Grants: the five views to the app only; the helper view to nobody ------
  run_as(NULL);
  SELECT LISTAGG(table_name || ':' || grantee, ', ') WITHIN GROUP (ORDER BY table_name)
  INTO   v_txt FROM user_tab_privs_made
  WHERE  table_name IN ('V_SESSION_ACTIONS', 'V_APP_BUSINESS_RULES', 'V_APP_USERS', 'V_APP_LOGIN_HISTORY',
                        'V_APP_ETL_RUNS', 'V_APP_REJECTED_RECORDS');
  expect_value('grants: five views, app only', v_txt,
               'V_APP_BUSINESS_RULES:TIS_APP_ROLE, V_APP_ETL_RUNS:TIS_APP_ROLE, V_APP_LOGIN_HISTORY:TIS_APP_ROLE, '
               || 'V_APP_REJECTED_RECORDS:TIS_APP_ROLE, V_APP_USERS:TIS_APP_ROLE');

  run_as(NULL);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test data rolled back, identifier cleared. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind
SELECT (SELECT COUNT(*) FROM app_users WHERE username LIKE 't\_%' ESCAPE '\')                  AS test_users,
       (SELECT COUNT(*) FROM role_permissions WHERE role_code = 'COACH' AND action_code = 'MANAGE_USERS') AS coach_manage_users,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST')                                   AS test_teams
FROM   dual;

SPOOL OFF
