-- =====================================================================
-- Tactical Intelligence System
-- Tests for audit logging (Phase 7)
--
-- Part 1 tries to TAMPER with the log using DDL (TRUNCATE, ALTER, DROP of
-- the protection). DDL commits implicitly, so Part 1 runs FIRST, while no
-- test data exists. Part 2 checks WHAT is recorded, in one transaction
-- that is ROLLED BACK at the end (audit rows included).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_audit.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase7/test_audit.txt

DECLARE
  c_hash  CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  c_hash2 CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHAS2';
  v_team NUMBER; v_p1 NUMBER; v_p2 NUMBER; v_admin NUMBER; v_coach NUMBER; v_lineup NUMBER;
  v_n NUMBER; v_before NUMBER; v_txt VARCHAR2(4000);
  v_start NUMBER;                                   -- audit rows above this id belong to this run
  v_rc SYS_REFCURSOR;
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 56) || SUBSTR(p_actual, 1, 100));
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 56) || 'expected ' || p_expected || ', got ' || NVL(SUBSTR(p_actual, 1, 100), 'NULL'));
    END IF;
  END;

  -- passes if the statement fails and ORA-20007 appears anywhere in the error stack
  PROCEDURE expect_protected(p_test VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 56) || 'ALLOWED (should be ORA-20007)');
  EXCEPTION
    WHEN OTHERS THEN
      IF INSTR(DBMS_UTILITY.FORMAT_ERROR_STACK, 'ORA-20007') > 0 THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 56)
          || SUBSTR(DBMS_UTILITY.FORMAT_ERROR_STACK, INSTR(DBMS_UTILITY.FORMAT_ERROR_STACK, 'ORA-20007'), 100));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 56) || 'wrong error: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  FUNCTION audit_count(p_table VARCHAR2, p_op VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM audit_log WHERE table_name = p_table AND operation = p_op AND audit_id > v_start;
    RETURN v;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Audit tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ', user ' || USER || ') ===');

  -- ===== Part 1: tampering (DDL) - before any test data ======================
  expect_protected('TRUNCATE the audit log',                   'TRUNCATE TABLE audit_log');
  expect_protected('disable all triggers of the audit log',    'ALTER TABLE audit_log DISABLE ALL TRIGGERS');
  expect_protected('disable the append-only trigger',          'ALTER TRIGGER trg_audit_log_append_only DISABLE');
  expect_protected('drop the append-only trigger',             'DROP TRIGGER trg_audit_log_append_only');
  BEGIN
    EXECUTE IMMEDIATE 'ALTER TRIGGER trg_audit_log_append_only COMPILE';
    v_txt := 'allowed';
  EXCEPTION WHEN OTHERS THEN v_txt := SUBSTR(SQLERRM, 1, 100);
  END;
  expect_value('recompiling it is still allowed (maintenance)', v_txt, 'allowed');
  SELECT COUNT(*) INTO v_n FROM user_triggers
  WHERE  trigger_name LIKE 'TRG\_AUDIT%' ESCAPE '\' AND status = 'ENABLED';
  expect_value('12 audit triggers enabled (11 tables + append-only)', TO_CHAR(v_n), '12');

  -- ===== Part 2: what is recorded (rolled back) =================================
  SELECT NVL(MAX(audit_id), 0) INTO v_start FROM audit_log;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-1, 'TEST PLAYER 1', v_team) RETURNING player_id INTO v_p1;
  INSERT INTO players (tm_player_id, full_name, current_team_id) VALUES (-2, 'TEST PLAYER 2', v_team) RETURNING player_id INTO v_p2;
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST ADMIN', 'ADMIN', c_hash)
  RETURNING user_id INTO v_admin;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach', 'TEST COACH', 'COACH', c_hash, v_team)
  RETURNING user_id INTO v_coach;

  SELECT new_values INTO v_txt FROM audit_log
  WHERE  table_name = 'APP_USERS' AND operation = 'INSERT' AND record_key = TO_CHAR(v_admin) AND audit_id > v_start;
  expect_value('new user audited, WITHOUT the password hash',
               CASE WHEN v_txt LIKE '%"username":"t_admin"%' AND v_txt NOT LIKE '%pbkdf2%'
                     AND v_txt NOT LIKE '%password_hash%' THEN 'yes' ELSE v_txt END, 'yes');

  -- a live business-rule change through the app's package
  DBMS_SESSION.SET_IDENTIFIER('t_admin');
  v_n := tis_admin_pkg.set_business_rule('YELLOW_CARD_LIMIT', 3);
  SELECT JSON_VALUE(old_values, '$.rule_value') || ' -> ' || JSON_VALUE(new_values, '$.rule_value')
         || ' by ' || app_username || ' (Oracle user ' || db_user || ')'
  INTO   v_txt FROM audit_log
  WHERE  table_name = 'BUSINESS_RULES' AND operation = 'UPDATE' AND record_key = 'YELLOW_CARD_LIMIT' AND audit_id > v_start;
  expect_value('rule change: old/new values, app user, Oracle user',
               v_txt, '5 -> 3 by t_admin (Oracle user TACTICAL_ADMIN)');

  -- an injury recorded by the coach, and the player's status change it causes
  DBMS_SESSION.SET_IDENTIFIER('t_coach');
  v_n := tis_squad_pkg.record_injury(v_p1, 'TEST hamstring', TRUNC(SYSDATE));
  SELECT app_username INTO v_txt FROM audit_log WHERE table_name = 'INJURIES' AND operation = 'INSERT' AND audit_id > v_start;
  expect_value('injury audited with the coach as author',      v_txt, 't_coach');
  SELECT JSON_VALUE(old_values, '$.status') || ' -> ' || JSON_VALUE(new_values, '$.status') INTO v_txt
  FROM   audit_log WHERE table_name = 'PLAYERS' AND operation = 'UPDATE' AND record_key = TO_CHAR(v_p1) AND audit_id > v_start;
  expect_value('the player''s status change is audited',      v_txt, 'AVAILABLE -> INJURED');

  -- password reset: audited as a change of password_changed_at, never as a hash
  DBMS_SESSION.SET_IDENTIFIER('t_admin');
  v_before := audit_count('APP_USERS', 'UPDATE');
  tis_auth_pkg.reset_password('t_coach', c_hash2);
  SELECT COUNT(*) INTO v_n FROM audit_log
  WHERE  table_name = 'APP_USERS' AND operation = 'UPDATE' AND audit_id > v_start
  AND    (old_values LIKE '%pbkdf2%' OR new_values LIKE '%pbkdf2%');
  expect_value('password reset audited, no hash in the log',
               (audit_count('APP_USERS', 'UPDATE') - v_before) || ' new row, ' || v_n || ' with a hash', '1 new row, 0 with a hash');

  -- a login timestamp is NOT audited (LOGIN_HISTORY records logins)
  v_before := audit_count('APP_USERS', 'UPDATE');
  UPDATE app_users SET last_login_at = SYSTIMESTAMP, failed_attempts = 0 WHERE user_id = v_coach;
  expect_value('login timestamp update: no audit noise',       TO_CHAR(audit_count('APP_USERS', 'UPDATE') - v_before), '0');

  -- removing a player from a lineup: the deleted row is kept as old values
  INSERT INTO lineups (team_id, formation_code, created_by) VALUES (v_team, '4-2-3-1', v_coach) RETURNING lineup_id INTO v_lineup;
  INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES (v_lineup, v_p2, 'Y', 1);
  DBMS_SESSION.SET_IDENTIFIER('t_coach');
  tis_lineup_pkg.remove_player(v_lineup, v_p2);
  SELECT JSON_VALUE(old_values, '$.slot_no') || ' / ' || NVL(DBMS_LOB.SUBSTR(new_values, 10, 1), 'no new values')
  INTO   v_txt FROM audit_log WHERE table_name = 'LINEUP_PLAYERS' AND operation = 'DELETE' AND audit_id > v_start;
  expect_value('deleted lineup row kept as old values',        v_txt, '1 / no new values');

  -- a change made directly in SQL (no app user) is still captured
  DBMS_SESSION.CLEAR_IDENTIFIER;
  UPDATE business_rules SET rule_value = 4 WHERE rule_code = 'YELLOW_CARD_LIMIT';
  SELECT NVL(app_username, '(no app user)') || ' / ' || db_user INTO v_txt FROM (
    SELECT * FROM audit_log WHERE table_name = 'BUSINESS_RULES' ORDER BY audit_id DESC) WHERE ROWNUM = 1;
  expect_value('direct SQL change: still audited (Oracle user)', v_txt, '(no app user) / TACTICAL_ADMIN');

  -- the log itself cannot be changed
  expect_protected('UPDATE an audit entry', 'UPDATE audit_log SET app_username = ''someone_else''');
  expect_protected('DELETE an audit entry', 'DELETE FROM audit_log');

  -- reading the log: ADMIN only (VIEW_AUDIT_LOG)
  DBMS_SESSION.SET_IDENTIFIER('t_admin');
  v_rc := tis_audit_pkg.audit_trail('BUSINESS_RULES', 10);
  v_n := 0;
  LOOP
    DECLARE
      r_id NUMBER; r_at TIMESTAMP; r_t VARCHAR2(30); r_op VARCHAR2(6); r_key VARCHAR2(100);
      r_app VARCHAR2(30); r_db VARCHAR2(128); r_old CLOB; r_new CLOB;
    BEGIN
      FETCH v_rc INTO r_id, r_at, r_t, r_op, r_key, r_app, r_db, r_old, r_new;
      EXIT WHEN v_rc%NOTFOUND;
      v_n := v_n + 1;
    END;
  END LOOP;
  CLOSE v_rc;
  expect_value('admin reads the audit trail (this run: 2 rows)', CASE WHEN v_n >= 2 THEN 'yes' ELSE TO_CHAR(v_n) END, 'yes');
  DBMS_SESSION.SET_IDENTIFIER('t_coach');
  BEGIN
    v_rc := tis_audit_pkg.audit_trail;
    v_txt := 'allowed';
  EXCEPTION WHEN OTHERS THEN v_txt := TO_CHAR(SQLCODE);
  END;
  expect_value('a coach cannot read it (ORA-20002)',            v_txt, '-20002');

  DBMS_SESSION.CLEAR_IDENTIFIER;
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. Part 2 rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

SELECT (SELECT rule_value FROM business_rules WHERE rule_code = 'YELLOW_CARD_LIMIT') AS yellow_limit,
       (SELECT COUNT(*) FROM audit_log)                     AS audit_rows,
       (SELECT COUNT(*) FROM app_users WHERE username LIKE 't\_%' ESCAPE '\') AS test_users,
       NVL(SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'), '(none)') AS identifier
FROM   dual;

SPOOL OFF
