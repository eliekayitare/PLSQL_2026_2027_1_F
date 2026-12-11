-- STEP 2 test, part 1: the session logic. Run as the owner account (EKDEV) (Run Script, F5) with View > DBMS Output on.
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_pass PLS_INTEGER := 0; v_fail PLS_INTEGER := 0; r CLOB; j JSON_OBJECT_T;
  PROCEDURE chk(p_label VARCHAR2, p_got VARCHAR2, p_exp VARCHAR2) IS
  BEGIN
    IF NVL(p_got, '~') = NVL(p_exp, '~') THEN v_pass := v_pass + 1; DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_label, 52) || p_got);
    ELSE v_fail := v_fail + 1; DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_label, 52) || 'got ' || p_got || ' expected ' || p_exp); END IF;
  END chk;
BEGIN
  pkg_session.end_session;
  chk('default role with nothing set', pkg_session.get_role, 'GUEST');
  chk('default actor', pkg_session.get_actor, 'GUEST:anonymous');
  r := pkg_session.start_guest('abc-123');
  chk('start_guest actor', pkg_session.get_actor, 'GUEST:abc-123');
  r := pkg_session.start_guest('bad id!');
  chk('start_guest with bad id becomes anonymous', pkg_session.get_actor, 'GUEST:anonymous');
  r := pkg_session.login_admin('admin');
  chk('login_admin admin', pkg_session.get_actor, 'ADMIN:admin');
  chk('is_admin after login (as outage_dw)', CASE WHEN pkg_session.is_admin THEN 'Y' ELSE 'N' END, 'Y');
  r := pkg_session.login_admin('nobody');
  j := JSON_OBJECT_T.parse(r);
  chk('login_admin unknown name gives error', j.get_string('error_code'), 'E014');
  chk('failed login returns to guest', pkg_session.get_role, 'GUEST');
  r := pkg_session.login_admin('guest');
  j := JSON_OBJECT_T.parse(r);
  chk('guest name cannot log in as admin', j.get_string('error_code'), 'E014');
  BEGIN
    pkg_session.require_admin;
    chk('require_admin as guest raises', 'no error', 'E014');
  EXCEPTION WHEN pkg_errors.e_app THEN
    chk('require_admin as guest raises', pkg_errors.code_of(SQLERRM), 'E014');
  END;
  UPDATE app_user SET status = 'DISABLED' WHERE user_name = 'admin';
  r := pkg_session.login_admin('admin');
  j := JSON_OBJECT_T.parse(r);
  chk('disabled admin cannot log in', j.get_string('error_code'), 'E014');
  ROLLBACK;
  r := pkg_session.login_admin('ADMIN');
  chk('name match ignores case', pkg_session.get_actor, 'ADMIN:admin');
  pkg_session.end_session;
  chk('end_session returns to guest', pkg_session.get_role, 'GUEST');
  DBMS_OUTPUT.PUT_LINE('--- passed ' || v_pass || ', failed ' || v_fail || ' of ' || (v_pass + v_fail));
END;
/