-- =====================================================================
-- Tactical Intelligence System
-- Tests for TIS_AUTH_PKG (Phase 5 / Task 5.1)
--
-- Login attempts are recorded in AUTONOMOUS transactions (they must
-- survive a failed login), so they cannot be rolled back. This test
-- therefore COMMITS its test accounts (usernames t_...) and DELETES them
-- and their login history at the end - also when a test fails.
-- The password "hashes" below are format-valid test strings, not real hashes.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_auth_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase5/test_auth_pkg.txt

DECLARE
  c_pre    CONSTANT VARCHAR2(40) := 'pbkdf2_sha256$600000$';
  c_tail   CONSTANT VARCHAR2(40) := '$TESTHASHTESTHASHTESTHASHTESTHASH';
  h_coach  CONSTANT VARCHAR2(120) := c_pre || 'SALTCOACH0000000' || c_tail || 'C1';
  h_coach2 CONSTANT VARCHAR2(120) := c_pre || 'SALTCOACH0000000' || c_tail || 'C2';
  h_coach3 CONSTANT VARCHAR2(120) := c_pre || 'SALTCOACH0000000' || c_tail || 'C3';
  h_admin  CONSTANT VARCHAR2(120) := c_pre || 'SALTADMIN0000000' || c_tail || 'A1';
  h_lock   CONSTANT VARCHAR2(120) := c_pre || 'SALTLOCK00000000' || c_tail || 'L1';
  h_off    CONSTANT VARCHAR2(120) := c_pre || 'SALTOFF000000000' || c_tail || 'O1';
  h_wrong  CONSTANT VARCHAR2(120) := c_pre || 'SALTCOACH0000000' || c_tail || 'XX';
  v_team   NUMBER;
  v_n      NUMBER;
  v_txt    VARCHAR2(200);
  v_txt2   VARCHAR2(200);
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE expect_ok(p_test VARCHAR2, p_call VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN ' || p_call || '; END;';
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || 'done');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'REFUSED: ' || SUBSTR(SQLERRM, 1, 110));
  END;

  PROCEDURE expect_error(p_test VARCHAR2, p_code PLS_INTEGER, p_call VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN ' || p_call || '; END;';
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'ACCEPTED (should be ORA' || p_code || ')');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || SUBSTR(SQLERRM, 1, 120));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'expected ORA' || p_code || ', got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected OR (p_actual IS NULL AND p_expected IS NULL) THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || NVL(p_actual, '(null)'));
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'expected ' || NVL(p_expected, '(null)')
                           || ', got ' || NVL(p_actual, '(null)'));
    END IF;
  END;

  FUNCTION login_call(p_user VARCHAR2, p_hash VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'x := tis_auth_pkg.login(''' || p_user || ''', ''' || p_hash || ''')';
  END;

  PROCEDURE cleanup IS
  BEGIN
    ROLLBACK;
    DBMS_SESSION.CLEAR_IDENTIFIER;
    DELETE FROM login_history
    WHERE  username_attempted LIKE 't\_%' ESCAPE '\' OR username_attempted LIKE 'ghost%'
       OR  user_id IN (SELECT user_id FROM app_users WHERE username LIKE 't\_%' ESCAPE '\');
    DELETE FROM app_users WHERE username LIKE 't\_%' ESCAPE '\';
    DELETE FROM teams WHERE country = 'TEST';
    COMMIT;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== TIS_AUTH_PKG tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');
  cleanup;                                         -- leftovers of an interrupted earlier run

  -- ---- Fixtures (COMMITTED: login attempts run in autonomous transactions) ----
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach', 'TEST COACH', 'COACH', h_coach, v_team);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_lock',  'TEST LOCK',  'COACH', h_lock,  v_team);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id, status)
  VALUES ('t_off', 'TEST OFF', 'COACH', h_off, v_team, 'INACTIVE');
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST ADMIN', 'ADMIN', h_admin);
  COMMIT;

  -- ---- Login parameters ----------------------------------------------------
  expect_value('params of a real user = its salt',         tis_auth_pkg.get_login_params('t_coach'), c_pre || 'SALTCOACH0000000');
  v_txt  := tis_auth_pkg.get_login_params('ghost_user');
  v_txt2 := tis_auth_pkg.get_login_params('ghost_user');
  expect_value('unknown user: same shape, stable fake salt',
               CASE WHEN v_txt = v_txt2 AND v_txt LIKE c_pre || '%' AND LENGTH(v_txt) = LENGTH(c_pre) + 24
                    THEN 'stable, 24-char salt' ELSE v_txt END, 'stable, 24-char salt');

  -- ---- Login / logout -------------------------------------------------------
  expect_ok('correct password signs in',                   login_call('t_coach', h_coach));
  expect_value('session now identifies the user',           tis_auth_pkg.whoami_username, 't_coach');
  expect_value('whoami: role',                              tis_auth_pkg.whoami_role, 'COACH');
  tis_auth_pkg.logout;
  expect_value('logout clears the identity',                tis_auth_pkg.whoami_username, NULL);
  expect_ok('username is case-insensitive',                login_call(' T_Coach ', h_coach));
  expect_error('wrong password',                -20005,    login_call('t_coach', h_wrong));
  expect_value('a failed login also signs OUT',             tis_auth_pkg.whoami_username, NULL);
  SELECT failed_attempts INTO v_n FROM app_users WHERE username = 't_coach';
  expect_value('failed attempt counted (kept after error)', TO_CHAR(v_n), '1');
  expect_error('unknown user: same answer as wrong password', -20005, login_call('ghost_user', h_wrong));
  SELECT COUNT(*) INTO v_n FROM login_history WHERE username_attempted = 'ghost_user' AND failure_reason = 'UNKNOWN_USER';
  expect_value('unknown-user attempt is in the history',    TO_CHAR(v_n), '1');
  expect_error('INACTIVE account (Rule 1)',     -20001,    login_call('t_off', h_off));

  -- ---- Lockout (LOGIN_MAX_FAILED_ATTEMPTS = 5) -------------------------------
  FOR i IN 1 .. 4 LOOP
    expect_error('wrong password ' || i || ' of 5',  -20005, login_call('t_lock', h_wrong));
  END LOOP;
  expect_error('5th wrong password locks the account', -20006, login_call('t_lock', h_wrong));
  expect_error('even the RIGHT password while locked', -20006, login_call('t_lock', h_lock));
  UPDATE app_users SET locked_until = SYSTIMESTAMP - INTERVAL '1' MINUTE WHERE username = 't_lock';
  COMMIT;                                               -- simulate: the lock time has passed
  expect_ok('after the lock expires, login works',        login_call('t_lock', h_lock));
  SELECT failed_attempts INTO v_n FROM app_users WHERE username = 't_lock';
  expect_value('successful login resets the counter',     TO_CHAR(v_n), '0');
  SELECT LISTAGG(NVL(failure_reason, 'SUCCESS') || ':' || n, ' ') WITHIN GROUP (ORDER BY failure_reason)
  INTO   v_txt
  FROM  (SELECT failure_reason, COUNT(*) AS n FROM login_history
         WHERE  username_attempted = 't_lock' GROUP BY failure_reason);
  expect_value('history of t_lock',                       v_txt, 'LOCKED:1 WRONG_PASSWORD:5 SUCCESS:1');

  -- ---- First-run bootstrap -------------------------------------------------
  expect_error('bootstrap refused once an ADMIN exists', -20002,
    'x := tis_auth_pkg.bootstrap_first_admin(''t_boot'', ''TEST'', ''' || h_admin || ''')');

  -- ---- User management (ADMIN) -----------------------------------------------
  expect_ok('admin signs in',                               login_call('t_admin', h_admin));
  expect_ok('admin creates a coach',
    'x := tis_auth_pkg.create_user(''t_new_coach'', ''TEST NEW'', ''COACH'', ' || v_team || ', ''' || h_coach || ''')');
  COMMIT;
  expect_error('duplicate username',            -20003,
    'x := tis_auth_pkg.create_user(''t_new_coach'', ''TEST'', ''COACH'', ' || v_team || ', ''' || h_coach || ''')');
  expect_error('plain-text password refused',   -20003,
    'x := tis_auth_pkg.create_user(''t_plain'', ''TEST'', ''SCOUT'', NULL, ''Password123'')');
  expect_error('coach without a club',          -20003,
    'x := tis_auth_pkg.create_user(''t_noclub'', ''TEST'', ''COACH'', NULL, ''' || h_coach || ''')');
  expect_error('admin cannot deactivate self',  -20003, 'tis_auth_pkg.set_user_status(''t_admin'', ''INACTIVE'')');
  expect_ok('admin deactivates a coach',                    'tis_auth_pkg.set_user_status(''t_coach'', ''INACTIVE'')');
  COMMIT;
  expect_error('deactivated coach cannot sign in', -20001,  login_call('t_coach', h_coach));
  expect_ok('admin signs in again',                         login_call('t_admin', h_admin));
  expect_ok('admin re-activates the coach',                 'tis_auth_pkg.set_user_status(''t_coach'', ''ACTIVE'')');
  expect_ok('admin resets the coach''s password',
    'tis_auth_pkg.reset_password(''t_coach'', ''' || h_coach2 || ''')');
  COMMIT;
  expect_error('old password no longer works',  -20005,     login_call('t_coach', h_coach));
  expect_ok('new password works',                           login_call('t_coach', h_coach2));
  expect_error('coach cannot create users',     -20002,
    'x := tis_auth_pkg.create_user(''t_other'', ''TEST'', ''SCOUT'', NULL, ''' || h_coach || ''')');

  -- ---- Own password ------------------------------------------------------------
  expect_error('change own password: wrong current one', -20005,
    'tis_auth_pkg.change_own_password(''' || h_wrong || ''', ''' || h_coach3 || ''')');
  expect_ok('change own password',
    'tis_auth_pkg.change_own_password(''' || h_coach2 || ''', ''' || h_coach3 || ''')');
  COMMIT;
  expect_ok('sign in with the changed password',            login_call('t_coach', h_coach3));

  cleanup;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Test accounts and their history deleted. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    cleanup;                                       -- never leave test accounts behind
    RAISE;
END;
/

-- Proof that nothing was left behind
SELECT (SELECT COUNT(*) FROM app_users)      AS app_users,
       (SELECT COUNT(*) FROM login_history)  AS login_history,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST') AS test_teams,
       NVL(SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'), '(none)') AS identifier
FROM   dual;

SPOOL OFF
