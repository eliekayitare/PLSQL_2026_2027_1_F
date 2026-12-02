/* =====================================================================
   AgriTrack Rwanda - 14_test_security.sql
   Proves that authentication and authorization work.
   Each test does something allowed or forbidden on purpose and checks
   that the system reacts correctly. Result: PASS or FAIL per test.
   ===================================================================== */

SET SERVEROUTPUT ON

DECLARE
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;

  PROCEDURE result (p_test IN VARCHAR2, p_ok IN BOOLEAN, p_detail IN VARCHAR2) IS
  BEGIN
    IF p_ok THEN v_pass := v_pass + 1; ELSE v_fail := v_fail + 1; END IF;
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_ok THEN 'PASS  ' ELSE 'FAIL  ' END ||
                         RPAD(p_test, 46) || p_detail);
  END result;

BEGIN
  DBMS_OUTPUT.PUT_LINE('---------------- AUTHENTICATION (who are you?) ----------------');

  -- 1. right username and password
  BEGIN
    pkg_security.login('patrick', 'Admin#2026');
    result('1. Correct login (patrick)', pkg_security.get_role = 'ADMIN',
           'logged in as ' || pkg_security.get_role);
  EXCEPTION WHEN OTHERS THEN result('1. Correct login (patrick)', FALSE, SQLERRM);
  END;

  -- 2. wrong password
  BEGIN
    pkg_security.login('patrick', 'wrong-password');
    result('2. Wrong password is refused', FALSE, 'login was accepted!');
  EXCEPTION
    WHEN pkg_errors.e_wrong_login THEN result('2. Wrong password is refused', TRUE, SQLERRM);
  END;

  -- 3. username that does not exist (same message: no hint for attackers)
  BEGIN
    pkg_security.login('hacker', 'Admin#2026');
    result('3. Unknown username is refused', FALSE, 'login was accepted!');
  EXCEPTION
    WHEN pkg_errors.e_wrong_login THEN result('3. Unknown username is refused', TRUE, SQLERRM);
  END;

  -- 4. inactive user: patrick deactivates jean, jean tries to log in
  BEGIN
    pkg_security.login('patrick', 'Admin#2026');
    pkg_security.set_active('jean', 'N');
    pkg_security.login('jean', 'Entry#2026');
    result('4. Inactive user is blocked', FALSE, 'login was accepted!');
  EXCEPTION
    WHEN pkg_errors.e_inactive_user THEN result('4. Inactive user is blocked', TRUE, SQLERRM);
  END;

  -- 5. user deactivated WHILE logged in is stopped at the next request
  BEGIN
    pkg_security.login('patrick', 'Admin#2026');
    pkg_security.set_active('jean', 'Y');            -- undo test 4
    pkg_security.set_active('divine', 'N');
    pkg_security.set_user(4);                        -- divine's next website request
    result('5. Deactivated during session is stopped', FALSE, 'request was accepted!');
  EXCEPTION
    WHEN pkg_errors.e_inactive_user THEN result('5. Deactivated during session is stopped', TRUE, SQLERRM);
  END;
  pkg_security.login('patrick', 'Admin#2026');
  pkg_security.set_active('divine', 'Y');            -- undo test 5

  -- 6. nobody logged in
  BEGIN
    pkg_security.logout;
    pkg_security.require_login;
    result('6. Not logged in is refused', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_not_logged_in THEN result('6. Not logged in is refused', TRUE, SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('---------------- AUTHORIZATION (what may you do?) ----------------');

  -- 7. ANALYST tries to add data
  BEGIN
    pkg_security.login('aline', 'Analyst#2026');
    pkg_security.require_role('ADMIN,DATA_ENTRY', 'add harvests');
    result('7. ANALYST cannot add harvests', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_no_permission THEN result('7. ANALYST cannot add harvests', TRUE, SQLERRM);
  END;

  -- 8. DATA_ENTRY may work in her own district
  BEGIN
    pkg_security.login('claudine', 'Entry#2026');            -- Musanze (43)
    pkg_security.require_role('ADMIN,DATA_ENTRY', 'add harvests');
    pkg_security.require_district(43, 'add a harvest');
    result('8. DATA_ENTRY allowed in own district', TRUE, 'claudine may add in Musanze');
  EXCEPTION WHEN OTHERS THEN result('8. DATA_ENTRY allowed in own district', FALSE, SQLERRM);
  END;

  -- 9. ... but not in another district
  BEGIN
    pkg_security.require_district(24, 'add a harvest');      -- Huye
    result('9. DATA_ENTRY refused in other district', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_wrong_district THEN result('9. DATA_ENTRY refused in other district', TRUE, SQLERRM);
  END;

  -- 10. DATA_ENTRY tries to approve (supervisor work)
  BEGIN
    pkg_security.require_role('ADMIN,SUPERVISOR', 'approve records');
    result('10. DATA_ENTRY cannot approve', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_no_permission THEN result('10. DATA_ENTRY cannot approve', TRUE, SQLERRM);
  END;

  -- 11. SUPERVISOR may approve
  BEGIN
    pkg_security.login('eric', 'Super#2026');
    pkg_security.require_role('ADMIN,SUPERVISOR', 'approve records');
    result('11. SUPERVISOR may approve', TRUE, 'eric may approve');
  EXCEPTION WHEN OTHERS THEN result('11. SUPERVISOR may approve', FALSE, SQLERRM);
  END;

  -- 12. SUPERVISOR tries to manage users
  BEGIN
    pkg_security.set_active('aline', 'N');
    result('12. SUPERVISOR cannot manage users', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_no_permission THEN result('12. SUPERVISOR cannot manage users', TRUE, SQLERRM);
  END;

  -- 13. ADMIN: a weak password is refused
  BEGIN
    pkg_security.login('patrick', 'Admin#2026');
    pkg_security.create_user('testuser', 'Test User', 'abc', 'ANALYST');
    result('13. Weak password refused', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_invalid_value THEN result('13. Weak password refused', TRUE, SQLERRM);
  END;

  -- 14. ADMIN cannot deactivate himself (somebody must stay admin)
  BEGIN
    pkg_security.set_active('patrick', 'N');
    result('14. Admin cannot deactivate himself', FALSE, 'accepted!');
  EXCEPTION
    WHEN pkg_errors.e_rule_broken THEN result('14. Admin cannot deactivate himself', TRUE, SQLERRM);
  END;

  pkg_security.logout;
  DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Result: ' || v_pass || ' passed, ' || v_fail || ' failed');
END;
/

-- ---------------------------------------------------------------------
-- The history: every login, logout and refusal of this test, with the
-- user, the role and the time (requirement 9)
-- ---------------------------------------------------------------------
SELECT a.audit_id,
       u.username,
       a.role_name,
       a.action,
       a.record_key,
       a.reason,
       TO_CHAR(a.changed_at, 'HH24:MI:SS') AS at_time
FROM   audit_history a
JOIN   app_user u ON u.user_id = a.user_id
WHERE  a.changed_at > SYSTIMESTAMP - INTERVAL '5' MINUTE
ORDER  BY a.audit_id;

-- every user is active again after the test
SELECT username, is_active FROM app_user ORDER BY user_id;