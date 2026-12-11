SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
-- 46_test_triggers.sql : tests of the step 4 triggers. Run as EKDEV after all_in_one_triggers.sql.
-- Every group ends with ROLLBACK, so contributions, history rows and data changes made here are undone.
-- Expected: 45 PASS lines and the last line "--- passed 45, failed 0 of 45".
DECLARE
  g_pass  PLS_INTEGER := 0;
  g_fail  PLS_INTEGER := 0;
  v_id    NUMBER;
  v_n     NUMBER;
  v_aid   NUMBER;
  v_by    VARCHAR2(200);
  v_st    VARCHAR2(50);
  v_old   VARCHAR2(1000);
  v_new   VARCHAR2(1000);
  v_app   VARCHAR2(5);
  v_txt   VARCHAR2(4000);
  v_role  VARCHAR2(20);
  v_ts    TIMESTAMP;
  v_found BOOLEAN;

  PROCEDURE chk(p_label IN VARCHAR2, p_got IN VARCHAR2, p_exp IN VARCHAR2) IS
  BEGIN
    IF (p_got IS NULL AND p_exp IS NULL) OR p_got = p_exp THEN
      g_pass := g_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS ' || p_label);
    ELSE
      g_fail := g_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL ' || p_label || ' got=[' || p_got || '] expected=[' || p_exp || ']');
    END IF;
  END chk;

  PROCEDURE expect_code(p_label IN VARCHAR2, p_sql IN VARCHAR2, p_code IN VARCHAR2) IS
    v_msg VARCHAR2(4000);
    v_got VARCHAR2(200);
  BEGIN
    BEGIN
      EXECUTE IMMEDIATE p_sql;
      v_got := 'NO ERROR';
    EXCEPTION
      WHEN OTHERS THEN
        v_msg := SQLERRM;
        v_got := NVL(pkg_errors.code_of(v_msg), 'RAW:' || SUBSTR(v_msg, 1, 80));
    END;
    chk(p_label, v_got, p_code);
  END expect_code;

  PROCEDURE as_guest(p_session IN VARCHAR2) IS
    v CLOB;
  BEGIN
    pkg_session.end_session;
    v := pkg_session.start_guest(p_session);
  END as_guest;

  PROCEDURE as_admin IS
    v CLOB;
  BEGIN
    pkg_session.end_session;
    v := pkg_session.login_admin('admin');
  END as_admin;

  PROCEDURE as_system IS
  BEGIN
    pkg_session.end_session;
  END as_system;
BEGIN
  as_system;
  ROLLBACK;

  -- ===== G1: a valid guest correction is accepted =====
  as_guest('T46A');
  INSERT INTO contribution (table_name, kind, row_key, column_name, new_value, note, applied)
  VALUES ('activity', 'CORRECTION', 'activity_id=A002', 'typical_kw', '2', 'Test note one', 'Y')
  RETURNING contribution_id INTO v_id;
  SELECT submitted_by, status, old_value, applied INTO v_by, v_st, v_old, v_app
    FROM contribution WHERE contribution_id = v_id;
  chk('G1 submitted_by is the guest', v_by, 'GUEST:T46A');
  chk('G1 status is PENDING', v_st, 'PENDING');
  chk('G1 old_value filled with the current typical_kw', v_old, '1.5');
  chk('G1 applied forced to N for a correction', v_app, 'N');
  ROLLBACK;

  -- ===== G2: a valid new alias row is accepted, applied Y is kept for sector_alias =====
  as_guest('T46B');
  INSERT INTO contribution (table_name, kind, payload_json, applied)
  VALUES ('sector_alias', 'NEW_ROW', '{"sector_id":344,"alias_text":"Zq Test Nick","alias_kind":"NICKNAME"}', 'Y')
  RETURNING contribution_id INTO v_id;
  SELECT status, applied INTO v_st, v_app FROM contribution WHERE contribution_id = v_id;
  chk('G2 new row status is PENDING', v_st, 'PENDING');
  chk('G2 applied Y kept for an alias new row', v_app, 'Y');
  SELECT COUNT(*) INTO v_n FROM change_history
   WHERE contribution_id = v_id AND event_type = 'SUBMIT' AND new_value LIKE 'NEW ROW:%';
  chk('G2 SUBMIT history shows the payload', TO_CHAR(v_n), '1');
  ROLLBACK;

  -- ===== G3: refusals =====
  as_guest('T46C');
  expect_code('G3 wrong table',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('zone_rule','CORRECTION','rule_id=1','rule_status','Permitted')]',
    'E016');
  expect_code('G3 new row into a table without new rows',
    q'[INSERT INTO contribution (table_name, kind, payload_json) VALUES ('station','NEW_ROW','{"station_name":"Zq Station"}')]',
    'E016');
  expect_code('G3 column not in the list',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A002','source_tag','HACK')]',
    'E017');
  expect_code('G3 value not a number',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A002','typical_kw','abc')]',
    'E018');
  expect_code('G3 negative value',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A002','typical_kw','-5')]',
    'E018');
  expect_code('G3 value above the range',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A002','typical_kw','1000000000')]',
    'E018');
  v_found := FALSE;
  FOR r IN (SELECT table_name, column_name FROM contributable_column
             WHERE data_type = 'TEXT' AND allowed_values IS NOT NULL
             ORDER BY table_name, column_name FETCH FIRST 1 ROW ONLY) LOOP
    v_found := TRUE;
    expect_code('G3 value not in the allowed list (' || r.table_name || '.' || r.column_name || ')',
      'INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('''
      || r.table_name || ''',''CORRECTION'',''x=1'',''' || r.column_name || ''',''zz_not_allowed'')',
      'E018');
  END LOOP;
  IF NOT v_found THEN
    chk('G3 value not in the allowed list (no text column with allowed values found)', 'none', 'E018');
  END IF;
  expect_code('G3 text with a less-than sign',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value, note) VALUES ('activity','CORRECTION','activity_id=A002','typical_kw','2','a <b> tag')]',
    'E018');
  expect_code('G3 new row without a required column',
    q'[INSERT INTO contribution (table_name, kind, payload_json) VALUES ('sector_alias','NEW_ROW','{"alias_text":"Zq Test Nick"}')]',
    'E018');
  expect_code('G3 new row with an unknown key',
    q'[INSERT INTO contribution (table_name, kind, payload_json) VALUES ('sector_alias','NEW_ROW','{"bogus_key":"x","sector_id":344,"alias_text":"Zq Test Nick","alias_kind":"NICKNAME"}')]',
    'E017');
  expect_code('G3 target row missing',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A99999','typical_kw','2')]',
    'E022');
  ROLLBACK;

  -- ===== G4: duplicate =====
  as_guest('T46D');
  INSERT INTO contribution (table_name, kind, row_key, column_name, new_value)
  VALUES ('activity', 'CORRECTION', 'activity_id=A002', 'typical_kw', '2');
  expect_code('G4 same contribution twice',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A002','typical_kw','2')]',
    'E025');
  ROLLBACK;

  -- ===== G5: hourly limit (setting lowered to 2 inside the test, rolled back after) =====
  as_system;
  UPDATE app_setting SET setting_value = 2 WHERE setting_name = 'guest_submissions_per_hour';
  as_guest('T46L');
  INSERT INTO contribution (table_name, kind, row_key, column_name, new_value)
  VALUES ('activity', 'CORRECTION', 'activity_id=A002', 'typical_kw', '2');
  INSERT INTO contribution (table_name, kind, row_key, column_name, new_value)
  VALUES ('activity', 'CORRECTION', 'activity_id=A002', 'typical_kw', '3');
  expect_code('G5 third contribution above the limit of 2',
    q'[INSERT INTO contribution (table_name, kind, row_key, column_name, new_value) VALUES ('activity','CORRECTION','activity_id=A002','typical_kw','4')]',
    'E019');
  ROLLBACK;
  chk('G5 setting is back to 10 after rollback', TO_CHAR(pkg_trg_util.setting('guest_submissions_per_hour')), '10');

  -- ===== G6: review rules and history =====
  as_guest('T46R');
  INSERT INTO contribution (table_name, kind, row_key, column_name, new_value)
  VALUES ('activity', 'CORRECTION', 'activity_id=A002', 'typical_kw', '2')
  RETURNING contribution_id INTO v_id;
  expect_code('G6 guest cannot approve',
    'UPDATE contribution SET status = ''APPROVED'' WHERE contribution_id = ' || v_id, 'E014');
  as_system;
  expect_code('G6 other columns cannot be changed',
    'UPDATE contribution SET new_value = ''9'' WHERE contribution_id = ' || v_id, 'E018');
  as_admin;
  BEGIN
    UPDATE contribution SET status = 'APPROVED', review_note = 'Test approve' WHERE contribution_id = v_id;
    v_txt := 'OK';
  EXCEPTION
    WHEN OTHERS THEN
      v_txt := SQLERRM;
  END;
  chk('G6 admin can approve', v_txt, 'OK');
  SELECT reviewed_by, status, CASE WHEN reviewed_at IS NULL THEN 'N' ELSE 'Y' END
    INTO v_by, v_st, v_app FROM contribution WHERE contribution_id = v_id;
  chk('G6 reviewed_by is the admin name', v_by, 'admin');
  chk('G6 reviewed_at is set', v_app, 'Y');
  chk('G6 status is APPROVED', v_st, 'APPROVED');
  expect_code('G6 second review',
    'UPDATE contribution SET status = ''REJECTED'' WHERE contribution_id = ' || v_id, 'E021');
  SELECT COUNT(*) INTO v_n FROM change_history WHERE contribution_id = v_id AND event_type = 'SUBMIT';
  chk('G6 history has one SUBMIT row', TO_CHAR(v_n), '1');
  SELECT COUNT(*), MAX(actor_role) INTO v_n, v_role FROM change_history
   WHERE contribution_id = v_id AND event_type = 'APPROVE';
  chk('G6 history has one APPROVE row', TO_CHAR(v_n), '1');
  chk('G6 APPROVE row written as ADMIN', v_role, 'ADMIN');
  ROLLBACK;

  -- ===== G7: verified rows are protected from guests =====
  v_ts := SYSTIMESTAMP;
  as_guest('T46P');
  expect_code('G7 guest cannot update a verified activity',
    q'[UPDATE activity SET typical_kw = 2 WHERE activity_id = 'A002']', 'E024');
  expect_code('G7 guest cannot update a table without a source tag',
    q'[UPDATE sector_zone SET is_dominant = is_dominant WHERE sector_id = 344]', 'E024');
  as_admin;
  BEGIN
    UPDATE activity SET typical_kw = 2 WHERE activity_id = 'A002';
    v_txt := 'OK';
  EXCEPTION
    WHEN OTHERS THEN
      v_txt := SQLERRM;
  END;
  chk('G7 admin can update the same activity', v_txt, 'OK');
  SELECT COUNT(*), MAX(old_value), MAX(new_value) INTO v_n, v_old, v_new FROM change_history
   WHERE table_name = 'activity' AND row_key = 'activity_id=A002' AND column_name = 'typical_kw'
     AND event_type = 'UPDATE' AND actor_role = 'ADMIN' AND changed_at >= v_ts;
  chk('G7 one UPDATE history row for the admin edit', TO_CHAR(v_n), '1');
  chk('G7 history old value', v_old, '1.5');
  chk('G7 history new value', v_new, '2');
  ROLLBACK;

  -- ===== G8: a guest inserts a nickname straight into sector_alias =====
  v_ts := SYSTIMESTAMP;
  as_guest('T46S');
  INSERT INTO sector_alias (sector_id, alias_text, alias_kind)
  VALUES (344, 'Zq Test Place', 'NICKNAME')
  RETURNING alias_id INTO v_aid;
  SELECT alias_key, source_tag, confidence, CASE WHEN alias_id >= 1000 THEN 'Y' ELSE 'N' END
    INTO v_old, v_new, v_st, v_app FROM sector_alias WHERE alias_id = v_aid;
  chk('G8 alias_key computed', v_old, pkg_resolve.norm_key('Zq Test Place'));
  chk('G8 alias_id from the sequence is 1000 or more', v_app, 'Y');
  chk('G8 source_tag is GUEST_UNVERIFIED', v_new, 'GUEST_UNVERIFIED');
  chk('G8 confidence defaults to LOW', v_st, 'LOW');
  SELECT COUNT(*), MAX(actor), MAX(actor_role) INTO v_n, v_by, v_role FROM change_history
   WHERE table_name = 'sector_alias' AND event_type = 'INSERT'
     AND row_key = 'alias_id=' || v_aid AND changed_at >= v_ts;
  chk('G8 history INSERT row is written by the guest', v_by, 'GUEST:T46S');
  chk('G8 history INSERT row has role GUEST', v_role, 'GUEST');
  ROLLBACK;

  -- ===== G9: history can never be changed, not even by SYSTEM =====
  as_system;
  expect_code('G9 update of history is refused', 'UPDATE change_history SET note = ''x'' WHERE 1 = 0', 'E026');
  expect_code('G9 delete of history is refused', 'DELETE FROM change_history WHERE 1 = 0', 'E026');
  ROLLBACK;

  as_system;
  DBMS_OUTPUT.PUT_LINE('--- passed ' || g_pass || ', failed ' || g_fail || ' of ' || (g_pass + g_fail));
END;
/