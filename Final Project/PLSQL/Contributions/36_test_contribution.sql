-- STEP 3 test: the new tables. Run as the owner account (EKDEV), Run Script (F5), View > DBMS Output on. It changes nothing (it rolls back).
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_pass PLS_INTEGER := 0; v_fail PLS_INTEGER := 0; n NUMBER; r CLOB; v_actor VARCHAR2(100);
  PROCEDURE chk(p_label VARCHAR2, p_got VARCHAR2, p_exp VARCHAR2) IS
  BEGIN
    IF NVL(p_got,'~') = NVL(p_exp,'~') THEN v_pass := v_pass + 1; DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_label, 58) || p_got);
    ELSE v_fail := v_fail + 1; DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_label, 58) || 'got ' || p_got || ' expected ' || p_exp); END IF;
  END chk;
  PROCEDURE expect(p_label VARCHAR2, p_sql VARCHAR2, p_code NUMBER) IS
    v_code NUMBER := 0;
  BEGIN
    BEGIN EXECUTE IMMEDIATE p_sql; EXCEPTION WHEN OTHERS THEN v_code := SQLCODE; END;
    chk(p_label, TO_CHAR(v_code), TO_CHAR(p_code));
    ROLLBACK;
  END expect;
BEGIN
  SELECT COUNT(*) INTO n FROM contributable_table; chk('contributable_table rows', TO_CHAR(n), '4');
  SELECT COUNT(*) INTO n FROM contributable_column; chk('contributable_column rows', TO_CHAR(n), '19');
  SELECT COUNT(*) INTO n FROM admin_scope; chk('admin_scope rows', TO_CHAR(n), '27');
  SELECT COUNT(*) INTO n FROM user_tab_columns WHERE table_name = 'REQUEST_LOG' AND column_name = 'ACTOR'; chk('request_log has the actor column', TO_CHAR(n), '1');
  expect('valid correction is accepted', 'INSERT INTO contribution (submitted_by, kind, table_name, row_key, column_name, new_value) VALUES (''GUEST:test'', ''CORRECTION'', ''activity'', ''activity_id=A001'', ''typical_kw'', ''2'')', 0);
  expect('valid new row is accepted', 'INSERT INTO contribution (submitted_by, kind, table_name, payload_json) VALUES (''GUEST:test'', ''NEW_ROW'', ''sector_alias'', ''{"sector_id":1,"alias_text":"Test","alias_kind":"NICKNAME"}'')', 0);
  expect('bad kind is refused (check constraint)', 'INSERT INTO contribution (submitted_by, kind, table_name, column_name, new_value) VALUES (''GUEST:test'', ''BAD'', ''activity'', ''typical_kw'', ''2'')', -2290);
  expect('table not on the list is refused (foreign key)', 'INSERT INTO contribution (submitted_by, kind, table_name, column_name, new_value) VALUES (''GUEST:test'', ''CORRECTION'', ''sector'', ''population'', ''2'')', -2291);
  expect('correction without a new value is refused', 'INSERT INTO contribution (submitted_by, kind, table_name, column_name) VALUES (''GUEST:test'', ''CORRECTION'', ''activity'', ''typical_kw'')', -2290);
  expect('new row without a payload is refused', 'INSERT INTO contribution (submitted_by, kind, table_name) VALUES (''GUEST:test'', ''NEW_ROW'', ''activity'')', -2290);
  expect('payload that is not JSON is refused', 'INSERT INTO contribution (submitted_by, kind, table_name, payload_json) VALUES (''GUEST:test'', ''NEW_ROW'', ''activity'', ''not json'')', -2290);
  expect('bad status is refused', 'INSERT INTO contribution (submitted_by, kind, table_name, column_name, new_value, status) VALUES (''GUEST:test'', ''CORRECTION'', ''activity'', ''typical_kw'', ''2'', ''MAYBE'')', -2290);
  expect('valid history row is accepted', 'INSERT INTO change_history (actor, actor_role, event_type, table_name, row_key) VALUES (''ADMIN:admin'', ''ADMIN'', ''ADMIN_EDIT'', ''activity'', ''activity_id=A001'')', 0);
  expect('bad history event is refused', 'INSERT INTO change_history (actor, actor_role, event_type, table_name) VALUES (''ADMIN:admin'', ''ADMIN'', ''HACK'', ''activity'')', -2290);
  expect('history pointing to a missing contribution is refused', 'INSERT INTO change_history (actor, actor_role, event_type, table_name, contribution_id) VALUES (''ADMIN:admin'', ''ADMIN'', ''APPROVE'', ''activity'', 999999)', -2291);
  -- the request log now records who asked (needs the updated pkg_errors from this step)
  pkg_session.end_session;
  r := pkg_advisor.check_activity_at_place('Gisenyi', NULL, 'Average urban home', NULL, 'step 3 test');
  SELECT actor INTO v_actor FROM request_log WHERE request_id = (SELECT MAX(request_id) FROM request_log);
  chk('request_log records the actor of a guest', v_actor, 'GUEST:anonymous');
  DBMS_OUTPUT.PUT_LINE('--- passed ' || v_pass || ', failed ' || v_fail || ' of ' || (v_pass + v_fail));
END;
/
