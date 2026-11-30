-- =====================================================================
-- Tactical Intelligence System
-- Tests for the security tables (sql/phase2/02_create_security_tables.sql)
--
-- Each bad row breaks exactly ONE rule, and a test only passes if that
-- exact constraint blocks it. Test rows are labelled TEST and ROLLED BACK.
-- The password hashes below are dummy strings in the right FORMAT only;
-- they are not hashes of any real password.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_security_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase2/test_security_tables.txt

DECLARE
  c_hash  CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team  NUMBER;
  v_user  NUMBER;
  v_pass  PLS_INTEGER := 0;
  v_fail  PLS_INTEGER := 0;

  PROCEDURE expect_reject(p_test VARCHAR2, p_expected VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 42) || 'bad row was ACCEPTED');
  EXCEPTION
    WHEN OTHERS THEN
      IF INSTR(SQLERRM, '.' || p_expected || ')') > 0 THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 42) || 'blocked by ' || p_expected);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 42) || 'expected ' || p_expected
                             || ' but got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_accept(p_test VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 42) || 'accepted');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 42) || 'valid row REJECTED: ' || SUBSTR(SQLERRM, 1, 90));
  END;

  PROCEDURE expect_count(p_test VARCHAR2, p_sql VARCHAR2, p_expected NUMBER) IS
    v_n NUMBER;
  BEGIN
    EXECUTE IMMEDIATE p_sql INTO v_n;
    IF v_n = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 42) || 'count = ' || v_n);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 42) || 'expected ' || p_expected || ', got ' || v_n);
    END IF;
  END;

  FUNCTION user_sql(p_username VARCHAR2, p_role VARCHAR2, p_team VARCHAR2 DEFAULT 'NULL',
                    p_hash VARCHAR2 DEFAULT NULL, p_status VARCHAR2 DEFAULT 'ACTIVE') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO app_users (username, full_name, role_code, password_hash, status, team_id) VALUES ('''
        || p_username || ''', ''TEST USER - rolled back'', ''' || p_role || ''', '''
        || NVL(p_hash, c_hash) || ''', ''' || p_status || ''', ' || p_team || ')';
  END;

  FUNCTION login_sql(p_user VARCHAR2, p_success VARCHAR2, p_reason VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO login_history (username_attempted, user_id, success, failure_reason) VALUES ('
        || '''test_login'', ' || p_user || ', ''' || p_success || ''', ' || p_reason || ')';
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Security table tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team;

  -- Seeded configuration matches the proposal
  expect_count('3 roles seeded',                 'SELECT COUNT(*) FROM app_roles', 3);
  expect_count('COACH may EDIT_LINEUP',
    'SELECT COUNT(*) FROM role_permissions WHERE role_code = ''COACH'' AND action_code = ''EDIT_LINEUP''', 1);
  expect_count('SCOUT may NOT EDIT_LINEUP',
    'SELECT COUNT(*) FROM role_permissions WHERE role_code = ''SCOUT'' AND action_code = ''EDIT_LINEUP''', 0);
  expect_count('only ADMIN may EDIT_BUSINESS_RULES',
    'SELECT COUNT(*) FROM role_permissions WHERE action_code = ''EDIT_BUSINESS_RULES'' AND role_code <> ''ADMIN''', 0);

  -- Valid rows must be ACCEPTED
  expect_accept('valid scout (no club needed)',  user_sql('test_scout', 'SCOUT'));
  expect_accept('valid coach linked to a club',  user_sql('test_coach', 'COACH', TO_CHAR(v_team)));
  SELECT user_id INTO v_user FROM app_users WHERE username = 'test_coach';
  expect_accept('successful login',              login_sql(TO_CHAR(v_user), 'Y', 'NULL'));
  expect_accept('failed login, unknown username', login_sql('NULL', 'N', '''UNKNOWN_USER'''));

  -- Invalid rows must be REJECTED by the right constraint
  expect_reject('plain-text password',           'CK_APP_USERS_PASSWORD_FORMAT',
                user_sql('test_plain', 'SCOUT', p_hash => 'Password123'));
  expect_reject('username with capitals/space',  'CK_APP_USERS_USERNAME',  user_sql('Test User', 'SCOUT'));
  expect_reject('duplicate username',            'UK_APP_USERS_USERNAME',  user_sql('test_scout', 'SCOUT'));
  expect_reject('coach without a club',          'CK_APP_USERS_COACH_TEAM', user_sql('test_coach2', 'COACH'));
  expect_reject('unknown role',                  'FK_APP_USERS_ROLE',      user_sql('test_player', 'PLAYER'));
  expect_reject('unknown club',                  'FK_APP_USERS_TEAM',      user_sql('test_coach3', 'COACH', '-1'));
  expect_reject('status BLOCKED',                'CK_APP_USERS_STATUS',
                user_sql('test_blocked', 'SCOUT', p_status => 'BLOCKED'));
  expect_reject('failed login without a reason', 'CK_LOGIN_HISTORY_OUTCOME', login_sql('NULL', 'N', 'NULL'));
  expect_reject('successful login with a reason', 'CK_LOGIN_HISTORY_OUTCOME',
                login_sql(TO_CHAR(v_user), 'Y', '''LOCKED'''));
  expect_reject('unknown failure reason',        'CK_LOGIN_HISTORY_REASON', login_sql('NULL', 'N', '''TYPO'''));
  expect_reject('permission for unknown action', 'FK_ROLE_PERMISSIONS_ACTION',
    'INSERT INTO role_permissions (role_code, action_code) VALUES (''ADMIN'', ''DELETE_EVERYTHING'')');
  expect_reject('same permission granted twice', 'PK_ROLE_PERMISSIONS',
    'INSERT INTO role_permissions (role_code, action_code) VALUES (''ADMIN'', ''MANAGE_USERS'')');

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind (and that no real users exist yet)
SELECT (SELECT COUNT(*) FROM app_users)                        AS app_users,
       (SELECT COUNT(*) FROM login_history)                    AS login_rows,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST')     AS test_teams,
       (SELECT COUNT(*) FROM role_permissions)                 AS permissions
FROM   dual;

SPOOL OFF
