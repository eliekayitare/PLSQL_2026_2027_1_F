-- =====================================================================
-- Tactical Intelligence System
-- Tests for TIS_SECURITY_PKG (Rule 1: ORA-20001, Rule 2: ORA-20002)
--
-- Signed-in users are simulated the way the Phase 5 login will do it:
-- DBMS_SESSION.SET_IDENTIFIER(<username>). Test users, a test team and a
-- temporary permission change are ROLLED BACK; the identifier is cleared.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_security_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase4/test_security_pkg.txt

DECLARE
  c_hash  CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team    NUMBER;
  v_coach   NUMBER;
  v_scout   NUMBER;
  v_tmp     NUMBER;
  v_pass    PLS_INTEGER := 0;
  v_fail    PLS_INTEGER := 0;

  PROCEDURE sign_in(p_username VARCHAR2) IS
  BEGIN
    IF p_username IS NULL THEN DBMS_SESSION.CLEAR_IDENTIFIER;
    ELSE DBMS_SESSION.SET_IDENTIFIER(p_username); END IF;
  END;

  PROCEDURE expect_allowed(p_test VARCHAR2, p_user VARCHAR2, p_action VARCHAR2) IS
    v_id NUMBER;
  BEGIN
    sign_in(p_user);
    v_id := tis_security_pkg.authorize(p_action);
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 50) || 'allowed (user_id ' || v_id || ')');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 50) || 'REFUSED: ' || SUBSTR(SQLERRM, 1, 100));
  END;

  PROCEDURE expect_error(p_test VARCHAR2, p_user VARCHAR2, p_action VARCHAR2, p_code PLS_INTEGER) IS
    v_id NUMBER;
  BEGIN
    sign_in(p_user);
    v_id := tis_security_pkg.authorize(p_action);
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 50) || 'ALLOWED (should be ORA' || p_code || ')');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 50) || SUBSTR(SQLERRM, 1, 120));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 50) || 'expected ORA' || p_code || ', got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 50) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 50) || 'expected ' || p_expected || ', got ' || p_actual);
    END IF;
  END;

  FUNCTION add_user(p_username VARCHAR2, p_role VARCHAR2, p_status VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO app_users (username, full_name, role_code, password_hash, status, team_id)
    VALUES (p_username, 'TEST USER - rolled back', p_role, c_hash, p_status,
            CASE WHEN p_role = 'COACH' THEN v_team END)
    RETURNING user_id INTO v_id;
    RETURN v_id;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== TIS_SECURITY_PKG tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team;
  v_coach := add_user('t_coach',     'COACH', 'ACTIVE');     -- coaches are linked to the test team
  v_tmp   := add_user('t_coach_off', 'COACH', 'INACTIVE');
  v_scout := add_user('t_scout',     'SCOUT', 'ACTIVE');
  v_tmp   := add_user('t_scout_off', 'SCOUT', 'INACTIVE');
  v_tmp   := add_user('t_admin',     'ADMIN', 'ACTIVE');

  -- Catalogue (PL/SQL cannot use a subquery inside a call argument: SELECT INTO first)
  SELECT COUNT(*) INTO v_tmp FROM error_codes WHERE error_number BETWEEN 20001 AND 20004;
  expect_value('catalogue holds ORA-20001..20004', TO_CHAR(v_tmp), '4');

  -- Who is acting?
  expect_error('nobody signed in',                         NULL,          'EDIT_LINEUP',         -20002);
  expect_error('signed in as a user that does not exist',  'ghost_user',  'EDIT_LINEUP',         -20002);

  -- Rule 2: role permissions
  expect_allowed('active COACH may EDIT_LINEUP',           't_coach',     'EDIT_LINEUP');
  expect_error('active SCOUT may not EDIT_LINEUP',         't_scout',     'EDIT_LINEUP',         -20002);
  expect_allowed('active SCOUT may SUBMIT_SCOUT_REPORT',   't_scout',     'SUBMIT_SCOUT_REPORT');
  expect_error('active COACH may not EDIT_BUSINESS_RULES', 't_coach',     'EDIT_BUSINESS_RULES', -20002);
  expect_allowed('active ADMIN may EDIT_BUSINESS_RULES',   't_admin',     'EDIT_BUSINESS_RULES');
  expect_error('active ADMIN may not EDIT_LINEUP',         't_admin',     'EDIT_LINEUP',         -20002);

  -- Rule 1: INACTIVE blocks EVERY action, checked before the role
  expect_error('INACTIVE coach, action the role allows',   't_coach_off', 'EDIT_LINEUP',         -20001);
  expect_error('INACTIVE scout, action the role forbids',  't_scout_off', 'EDIT_LINEUP',         -20001);
  expect_error('INACTIVE scout, harmless VIEW_PREDICTIONS','t_scout_off', 'VIEW_PREDICTIONS',    -20001);

  -- Programming errors are caught, not silently allowed
  expect_error('unknown action code',                      't_admin',     'DELETE_EVERYTHING',   -20009);

  -- Changes take effect immediately (read at call time)
  UPDATE app_users SET status = 'ACTIVE' WHERE username = 't_coach_off';
  expect_allowed('re-activated coach is allowed at once',  't_coach_off', 'EDIT_LINEUP');
  UPDATE app_users SET status = 'INACTIVE' WHERE username = 't_coach';
  expect_error('deactivated coach is blocked at once',     't_coach',     'EDIT_LINEUP',         -20001);
  DELETE FROM role_permissions WHERE role_code = 'COACH' AND action_code = 'RECORD_INJURY';
  expect_error('revoked permission is refused at once',    't_coach_off', 'RECORD_INJURY',       -20002);

  -- can(): Y/N for menus, never raises
  expect_value('can(): scout EDIT_LINEUP',         tis_security_pkg.can(v_scout, 'EDIT_LINEUP'), 'N');
  expect_value('can(): scout SUBMIT_SCOUT_REPORT', tis_security_pkg.can(v_scout, 'SUBMIT_SCOUT_REPORT'), 'Y');
  expect_value('can(): inactive user, any action',
    tis_security_pkg.can(v_coach, 'VIEW_PREDICTIONS'), 'N');

  -- The message explains itself (catalogue text + detail)
  BEGIN
    sign_in('t_scout_off');
    v_tmp := tis_security_pkg.authorize('VIEW_PREDICTIONS');
  EXCEPTION
    WHEN OTHERS THEN
      expect_value('ORA-20001 message is readable',
        CASE WHEN SQLERRM LIKE '%INACTIVE%t_scout_off%' THEN 'yes' ELSE 'no: ' || SQLERRM END, 'yes');
  END;

  sign_in(NULL);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test data rolled back, identifier cleared. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind
SELECT (SELECT COUNT(*) FROM app_users WHERE username LIKE 't\_%' ESCAPE '\')       AS test_users,
       (SELECT COUNT(*) FROM role_permissions WHERE role_code = 'COACH')            AS coach_permissions,
       NVL(SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'), '(none)')                   AS identifier
FROM   dual;

SPOOL OFF
