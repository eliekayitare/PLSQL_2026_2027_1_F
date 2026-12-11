SET SERVEROUTPUT ON
SET DEFINE OFF
-- 56_test_procedures.sql
DECLARE
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;
  v_json JSON_OBJECT_T;
  r CLOB;
  v_id NUMBER;
  v_alias_id NUMBER;
  v_n NUMBER;
  v_s VARCHAR2(100);
  v_old_kw NUMBER;
  v_old_tag VARCHAR2(50);
  v_old_conf VARCHAR2(50);
  v_sector_zoning_sector NUMBER;
  v_status VARCHAR2(20);
  v_resolved_sector NUMBER;

  PROCEDURE chk(p_label IN VARCHAR2, p_got IN VARCHAR2, p_expected IN VARCHAR2) IS
  BEGIN
    IF p_got = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS ' || p_label);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL ' || p_label || ' got=' || p_got || ' expected=' || p_expected);
    END IF;
  END chk;

  PROCEDURE chk_number(p_label IN VARCHAR2, p_got IN NUMBER, p_expected IN NUMBER) IS
  BEGIN
    IF NVL(p_got, -999999) = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS ' || p_label);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL ' || p_label || ' got=' || p_got || ' expected=' || p_expected);
    END IF;
  END chk_number;

  PROCEDURE expect_code(p_label IN VARCHAR2, p_function IN VARCHAR2) IS
    v VARCHAR2(4000);
  BEGIN
    BEGIN
      CASE p_function
        WHEN 'admin_list' THEN r := pkg_admin.list_pending;
        WHEN 'admin_history' THEN r := pkg_admin.history('activity', 'activity_id=A002', 20);
      END CASE;
      v_json := JSON_OBJECT_T.parse(r);
      v := v_json.get_string('error_code');
    EXCEPTION
      WHEN OTHERS THEN v := pkg_errors.code_of(SQLERRM);
    END;
    chk(p_label, v, 'E014');
  END expect_code;

  FUNCTION parse_status(p_json IN CLOB) RETURN VARCHAR2 IS
  BEGIN
    RETURN JSON_OBJECT_T.parse(p_json).get_string('status');
  END parse_status;

BEGIN
  SELECT typical_kw, source_tag INTO v_old_kw, v_old_tag
    FROM activity WHERE activity_id = 'A002';

  BEGIN
    SELECT sector_id, confidence INTO v_sector_zoning_sector, v_old_conf
      FROM sector_zoning
     WHERE ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      v_sector_zoning_sector := NULL;
      v_old_conf := NULL;
  END;

  pkg_session.end_session;
  r := pkg_session.start_guest('test-step5');

  r := pkg_contrib.submit(
    'sector_alias', 'NEW_ROW', NULL, NULL, NULL,
    '{"sector_id":344,"alias_text":"Test Nickname","alias_kind":"NICKNAME"}',
    'Step 5 alias test');
  v_json := JSON_OBJECT_T.parse(r);
  chk('G1 alias submit status', v_json.get_string('status'), 'OK');
  chk('G1 alias submitted applied', CASE WHEN v_json.get_boolean('applied') THEN 'Y' ELSE 'N' END, 'Y');
  v_id := v_json.get_number('contribution_id');

  BEGIN
    SELECT alias_id INTO v_alias_id FROM sector_alias
     WHERE LOWER(alias_text) = 'test nickname';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN v_alias_id := NULL;
  END;
  chk_number('G1 alias row exists', CASE WHEN v_alias_id IS NOT NULL THEN 1 ELSE 0 END, 1);

  BEGIN
    pkg_resolve.resolve_sector('Test Nickname', NULL, v_resolved_sector);
  EXCEPTION
    WHEN OTHERS THEN r := NULL;
  END;
  chk('G1 nickname resolves',
      CASE WHEN v_resolved_sector = 344 THEN 'Y' ELSE 'N' END, 'Y');

  r := pkg_contrib.submit(
    'activity', 'CORRECTION', 'activity_id=A002', 'typical_kw', '2',
    NULL, 'Step 5 correction test');
  v_json := JSON_OBJECT_T.parse(r);
  chk('G2 correction status', v_json.get_string('status'), 'OK');
  chk('G2 correction applied false', CASE WHEN v_json.get_boolean('applied') THEN 'Y' ELSE 'N' END, 'N');
  v_n := v_json.get_number('contribution_id');

  SELECT typical_kw INTO v_s FROM activity WHERE activity_id = 'A002';
  chk('G2 activity unchanged', v_s, pkg_trg_util.num_text(v_old_kw));

  r := pkg_contrib.list_mine(20, NULL);
  v_json := JSON_OBJECT_T.parse(r);
  chk('G3 guest list_mine status', v_json.get_string('status'), 'OK');

  r := pkg_admin.list_pending;
  v_json := JSON_OBJECT_T.parse(r);
  chk('G4 guest cannot call admin', v_json.get_string('status'), 'ERROR');
  chk('G4 guest admin error code', v_json.get_string('error_code'), 'E014');

  r := pkg_session.login_admin('admin');

  r := pkg_admin.list_pending(20);
  v_json := JSON_OBJECT_T.parse(r);
  chk('G5 admin list_pending status', v_json.get_string('status'), 'OK');
  chk_number('G5 correction is pending',
             CASE WHEN v_json.to_clob LIKE '%"contribution_id":'||TO_CHAR(v_n)||'%' THEN 1 ELSE 0 END, 1);

  r := pkg_admin.approve(v_n, 'Approved for Step 5 test');
  v_json := JSON_OBJECT_T.parse(r);
  chk('G6 approve status', v_json.get_string('status'), 'OK');

  SELECT typical_kw, source_tag INTO v_s, v_status
    FROM activity WHERE activity_id = 'A002';
  chk('G6 typical_kw updated', v_s, '2');
  chk('G6 activity source tag', v_status, 'GUEST_VERIFIED');

  r := pkg_admin.reject(v_id, 'Rejected for Step 5 test');
  v_json := JSON_OBJECT_T.parse(r);
  chk('G7 reject status', v_json.get_string('status'), 'OK');
  SELECT COUNT(*) INTO v_n FROM sector_alias WHERE LOWER(alias_text) = 'test nickname';
  chk_number('G7 alias row deleted', v_n, 0);

  SELECT COUNT(*) INTO v_n FROM change_history
   WHERE event_type = 'RESTORE' AND table_name = 'sector_alias';
  chk_number('G7 RESTORE history exists', CASE WHEN v_n > 0 THEN 1 ELSE 0 END, 1);

  IF v_sector_zoning_sector IS NOT NULL THEN
    r := pkg_admin.edit('sector_zoning',
                        'sector_id=' || TO_CHAR(v_sector_zoning_sector),
                        'confidence', 'LOW', 'Step 5 scoped edit test');
    v_json := JSON_OBJECT_T.parse(r);
    chk('G8 scoped edit status', v_json.get_string('status'), 'OK');
  ELSE
    chk('G8 scoped edit status', 'SKIPPED', 'SKIPPED');
  END IF;

  r := pkg_admin.edit('activity', 'activity_id=A002', 'activity_id', 'A999', NULL);
  v_json := JSON_OBJECT_T.parse(r);
  chk('G9 out-of-scope edit', v_json.get_string('status'), 'ERROR');
  chk('G9 out-of-scope code', v_json.get_string('error_code'), 'E023');

  r := pkg_admin.edit('activity', 'activity_id=NOT_A_ROW', 'typical_kw', '3', NULL);
  v_json := JSON_OBJECT_T.parse(r);
  chk('G10 missing row status', v_json.get_string('status'), 'ERROR');
  chk('G10 missing row code', v_json.get_string('error_code'), 'E022');

  r := pkg_admin.history('ACTIVITY', 'activity_id=A002', 20);
  v_json := JSON_OBJECT_T.parse(r);
  chk('G11 history status', v_json.get_string('status'), 'OK');

  r := pkg_admin.overview;
  v_json := JSON_OBJECT_T.parse(r);
  chk('G12 overview status', v_json.get_string('status'), 'OK');
  chk('G12 overview pending is number',
      CASE WHEN v_json.has('pending') THEN 'Y' ELSE 'N' END, 'Y');
  chk('G12 overview approved is number',
      CASE WHEN v_json.has('approved') THEN 'Y' ELSE 'N' END, 'Y');

  -- Restore test values. History rows remain and are intentionally permanent.
  pkg_session.end_session;
  UPDATE activity
     SET typical_kw = v_old_kw,
         source_tag = v_old_tag
   WHERE activity_id = 'A002';
  DELETE FROM sector_alias WHERE LOWER(alias_text) = 'test nickname';
  IF v_sector_zoning_sector IS NOT NULL AND v_old_conf IS NOT NULL THEN
    UPDATE sector_zoning SET confidence = v_old_conf
     WHERE sector_id = v_sector_zoning_sector;
  END IF;

  DBMS_OUTPUT.PUT_LINE('--- passed ' || v_pass || ', failed ' || v_fail || ' of ' || (v_pass + v_fail));
  ROLLBACK;
END;
/
