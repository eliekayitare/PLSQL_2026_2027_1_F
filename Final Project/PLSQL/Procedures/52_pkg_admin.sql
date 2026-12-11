SET DEFINE OFF
-- 52_pkg_admin.sql
-- PKG_ADMIN: administrator review and scoped edit procedures.
CREATE OR REPLACE PACKAGE pkg_admin AS
  FUNCTION list_pending(p_limit IN NUMBER DEFAULT 20) RETURN CLOB;
  FUNCTION approve(p_contribution_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION reject(p_contribution_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION edit(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2,
                p_new_value IN VARCHAR2, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION add_row(p_table IN VARCHAR2, p_payload IN CLOB, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION history(p_table IN VARCHAR2 DEFAULT NULL, p_row_key IN VARCHAR2 DEFAULT NULL,
                  p_limit IN NUMBER DEFAULT 20) RETURN CLOB;
  FUNCTION overview RETURN CLOB;
END pkg_admin;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_admin AS

  c_num_regex CONSTANT VARCHAR2(60) := '^-?[0-9]{1,15}(\.[0-9]{1,6})?$';

  FUNCTION has_table(p_table IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM admin_table
     WHERE UPPER(table_name) = UPPER(TRIM(p_table));
    RETURN v_cnt > 0;
  END has_table;

  FUNCTION text_is_safe(p_text IN VARCHAR2) RETURN BOOLEAN IS
    v VARCHAR2(32767) := LOWER(p_text);
  BEGIN
    IF INSTR(v, '<') > 0 OR INSTR(v, '>') > 0 OR INSTR(v, '--') > 0 OR INSTR(v, '/*') > 0
       OR INSTR(v, 'http://') > 0 OR INSTR(v, 'https://') > 0 THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END text_is_safe;

  PROCEDURE check_admin_scope(p_table IN VARCHAR2, p_column IN VARCHAR2, p_new_value IN VARCHAR2,
                              p_for_insert IN BOOLEAN DEFAULT FALSE) IS
    v_cnt NUMBER;
    v_type user_tab_columns.data_type%TYPE;
    v_len user_tab_columns.char_length%TYPE;
  BEGIN
    IF p_for_insert THEN
      SELECT COUNT(*) INTO v_cnt FROM admin_scope
       WHERE UPPER(table_name) = UPPER(TRIM(p_table))
         AND UPPER(column_name) = UPPER(TRIM(p_column))
         AND can_insert = 'Y';
    ELSE
      SELECT COUNT(*) INTO v_cnt FROM admin_scope
       WHERE UPPER(table_name) = UPPER(TRIM(p_table))
         AND UPPER(column_name) = UPPER(TRIM(p_column))
         AND can_update = 'Y';
    END IF;
    IF v_cnt = 0 THEN pkg_errors.raise_app('E023'); END IF;
    BEGIN
      SELECT data_type, char_length INTO v_type, v_len FROM user_tab_columns
       WHERE table_name = UPPER(TRIM(p_table)) AND column_name = UPPER(TRIM(p_column));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E023');
    END;
    IF p_new_value IS NULL OR TRIM(p_new_value) IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    IF v_type = 'NUMBER' THEN
      IF REGEXP_INSTR(TRIM(p_new_value), c_num_regex) = 0 THEN pkg_errors.raise_app('E018'); END IF;
    ELSIF v_type IN ('VARCHAR2', 'CHAR') THEN
      IF LENGTH(p_new_value) > v_len OR text_is_safe(p_new_value) THEN pkg_errors.raise_app('E018'); END IF;
    ELSE
      pkg_errors.raise_app('E018');
    END IF;
  END check_admin_scope;

  PROCEDURE check_edit_limit IS
    v_limit NUMBER;
    v_count NUMBER;
    v_actor VARCHAR2(200);
  BEGIN
    v_limit := pkg_trg_util.setting('admin_edits_per_hour');
    v_actor := pkg_trg_util.actor;
    SELECT COUNT(*) INTO v_count FROM change_history
     WHERE actor = v_actor AND event_type = 'ADMIN_EDIT'
       AND changed_at >= SYSTIMESTAMP - INTERVAL '1' HOUR;
    IF v_limit IS NOT NULL AND v_count >= v_limit THEN pkg_errors.raise_app('E027'); END IF;
  END check_edit_limit;

  FUNCTION constraint_error(p_sqlcode IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_sqlcode = -1 THEN RETURN 'E025'; END IF;
    IF p_sqlcode IN (-2291, -2290, -12899) THEN RETURN 'E018'; END IF;
    RETURN NULL;
  END constraint_error;

  FUNCTION list_pending(p_limit IN NUMBER DEFAULT 20) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'list_pending';
    v_req NUMBER;
    v_lim PLS_INTEGER := LEAST(GREATEST(NVL(TRUNC(p_limit), 20), 1), 100);
    j JSON_OBJECT_T := JSON_OBJECT_T();
    arr JSON_ARRAY_T := JSON_ARRAY_T();
    o JSON_OBJECT_T;
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(NULL, c_tool, NULL);
    FOR r IN (SELECT * FROM contribution
               WHERE status = 'PENDING'
               ORDER BY submitted_at ASC, contribution_id ASC
               FETCH FIRST v_lim ROWS ONLY) LOOP
      o := JSON_OBJECT_T();
      pkg_rowops.put_n(o, 'contribution_id', r.contribution_id);
      pkg_rowops.put_s(o, 'table', LOWER(r.table_name));
      pkg_rowops.put_s(o, 'kind', r.kind);
      pkg_rowops.put_s(o, 'row_key', r.row_key);
      pkg_rowops.put_s(o, 'column', LOWER(r.column_name));
      pkg_rowops.put_s(o, 'old_value', r.old_value);
      pkg_rowops.put_s(o, 'new_value', r.new_value);
      pkg_rowops.put_s(o, 'payload_json', r.payload_json);
      pkg_rowops.put_s(o, 'submitted_by', r.submitted_by);
      pkg_rowops.put_s(o, 'submitted_at', pkg_rowops.ts_text(r.submitted_at));
      pkg_rowops.put_s(o, 'note', r.note);
      pkg_rowops.put_s(o, 'status', r.status);
      pkg_rowops.put_b(o, 'applied', r.applied = 'Y');
      arr.append(o);
    END LOOP;
    j.put('status', 'OK');
    j.put('items', arr);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END list_pending;

  FUNCTION approve(p_contribution_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'approve';
    v_req NUMBER;
    v_con contribution%ROWTYPE;
    v_key VARCHAR2(200);
    v_code VARCHAR2(10);
    j JSON_OBJECT_T := JSON_OBJECT_T();
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(p_note, c_tool, NULL);
    SAVEPOINT sp_approve;
    BEGIN
      SELECT * INTO v_con FROM contribution
       WHERE contribution_id = p_contribution_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E020');
    END;
    IF v_con.status <> 'PENDING' THEN pkg_errors.raise_app('E021'); END IF;
    IF p_note IS NOT NULL AND LENGTH(p_note) > 500 THEN pkg_errors.raise_app('E018'); END IF;

    pkg_trg_util.g_contribution_id := v_con.contribution_id;
    pkg_trg_util.g_note := p_note;
    IF v_con.kind IN ('CORRECTION', 'MISSING') THEN
      pkg_trg_util.g_event_type := 'UPDATE';
      pkg_rowops.update_col(v_con.table_name, v_con.row_key, v_con.column_name,
                            v_con.new_value,
                            CASE WHEN UPPER(v_con.table_name) IN ('SECTOR_ALIAS','ACTIVITY','STATION')
                                  THEN 'GUEST_VERIFIED' ELSE NULL END);
    ELSE
      pkg_trg_util.g_event_type := 'INSERT';
      v_key := pkg_rowops.insert_row(v_con.table_name, v_con.payload_json, 'CONTRIB', 'GUEST_VERIFIED');
      UPDATE contribution SET applied = 'Y', applied_at = SYSTIMESTAMP, applied_row_key = v_key
       WHERE contribution_id = v_con.contribution_id;
    END IF;

    pkg_trg_util.g_event_type := 'APPROVE';
    UPDATE contribution SET status = 'APPROVED', review_note = p_note
     WHERE contribution_id = v_con.contribution_id;

    pkg_trg_util.g_contribution_id := NULL;
    pkg_trg_util.g_event_type := NULL;
    pkg_trg_util.g_note := NULL;
    j.put('status', 'OK');
    j.put('contribution_id', v_con.contribution_id);
    j.put('status_value', 'APPROVED');
    j.put('applied', v_con.kind = 'NEW_ROW');
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_approve; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      v_code := constraint_error(SQLCODE);
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_approve; EXCEPTION WHEN OTHERS THEN NULL; END;
      IF v_code IS NOT NULL THEN
        RETURN pkg_rowops.fail(v_req, -20001, 'APP:' || v_code,
                               SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
      END IF;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END approve;

  FUNCTION reject(p_contribution_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'reject';
    v_req NUMBER;
    v_con contribution%ROWTYPE;
    j JSON_OBJECT_T := JSON_OBJECT_T();
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(p_note, c_tool, NULL);
    SAVEPOINT sp_reject;
    BEGIN
      SELECT * INTO v_con FROM contribution
       WHERE contribution_id = p_contribution_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E020');
    END;
    IF v_con.status <> 'PENDING' THEN pkg_errors.raise_app('E021'); END IF;
    IF p_note IS NOT NULL AND LENGTH(p_note) > 500 THEN pkg_errors.raise_app('E018'); END IF;

    pkg_trg_util.g_contribution_id := v_con.contribution_id;
    pkg_trg_util.g_note := p_note;
    IF v_con.applied = 'Y' THEN
      pkg_trg_util.g_event_type := 'RESTORE';
      pkg_rowops.delete_row(v_con.table_name, v_con.applied_row_key);
    END IF;
    pkg_trg_util.g_event_type := 'REJECT';
    UPDATE contribution SET status = 'REJECTED', review_note = p_note
     WHERE contribution_id = v_con.contribution_id;
    pkg_trg_util.g_contribution_id := NULL;
    pkg_trg_util.g_event_type := NULL;
    pkg_trg_util.g_note := NULL;

    j.put('status', 'OK');
    j.put('contribution_id', v_con.contribution_id);
    j.put('status_value', 'REJECTED');
    j.put('restored', v_con.applied = 'Y');
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_reject; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_reject; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END reject;

  FUNCTION edit(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2,
                p_new_value IN VARCHAR2, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'edit';
    v_req NUMBER;
    v_old VARCHAR2(1000);
    v_cnt NUMBER;
    j JSON_OBJECT_T := JSON_OBJECT_T();
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(p_note, c_tool, NULL);
    SAVEPOINT sp_edit;
    IF LENGTH(p_note) > 500 OR LENGTH(p_row_key) > 200 OR LENGTH(p_new_value) > 1000 THEN
      pkg_errors.raise_app('E018');
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM admin_scope
     WHERE UPPER(table_name) = UPPER(TRIM(p_table))
       AND UPPER(column_name) = UPPER(TRIM(p_column))
       AND can_update = 'Y';
    IF v_cnt = 0 THEN pkg_errors.raise_app('E023'); END IF;
    pkg_trg_util.check_target_row(p_table, p_row_key);
    BEGIN
      SELECT COUNT(*) INTO v_cnt FROM contributable_column
       WHERE UPPER(table_name) = UPPER(TRIM(p_table))
         AND UPPER(column_name) = UPPER(TRIM(p_column));
    EXCEPTION WHEN OTHERS THEN v_cnt := 0;
    END;
    IF v_cnt > 0 THEN
      pkg_trg_util.validate_value(p_table, p_column, p_new_value);
    ELSE
      check_admin_scope(p_table, p_column, p_new_value, FALSE);
    END IF;
    check_edit_limit;
    v_old := pkg_trg_util.current_value(p_table, p_row_key, p_column);
    pkg_trg_util.g_contribution_id := NULL;
    pkg_trg_util.g_event_type := 'ADMIN_EDIT';
    pkg_trg_util.g_note := p_note;
    pkg_rowops.update_col(p_table, p_row_key, p_column, p_new_value, NULL);
    pkg_trg_util.g_contribution_id := NULL;
    pkg_trg_util.g_event_type := NULL;
    pkg_trg_util.g_note := NULL;

    j.put('status', 'OK');
    j.put('table', LOWER(TRIM(p_table)));
    j.put('row_key', p_row_key);
    j.put('column', LOWER(TRIM(p_column)));
    j.put('old_value', v_old);
    j.put('new_value', p_new_value);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_edit; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_edit; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END edit;

  FUNCTION add_row(p_table IN VARCHAR2, p_payload IN CLOB, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'add_row';
    v_req NUMBER;
    v_obj JSON_OBJECT_T;
    v_keys JSON_KEY_LIST;
    v_key VARCHAR2(200);
    v_cnt NUMBER;
    j JSON_OBJECT_T := JSON_OBJECT_T();
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(p_note, c_tool, NULL);
    SAVEPOINT sp_add;
    IF p_note IS NOT NULL AND LENGTH(p_note) > 500 THEN pkg_errors.raise_app('E018'); END IF;
    IF NOT has_table(p_table) THEN pkg_errors.raise_app('E016'); END IF;
    BEGIN
      v_obj := JSON_OBJECT_T.parse(p_payload);
    EXCEPTION
      WHEN OTHERS THEN pkg_errors.raise_app('E018');
    END;
    v_keys := v_obj.get_keys;
    IF v_keys IS NULL OR v_keys.COUNT = 0 THEN pkg_errors.raise_app('E018'); END IF;
    FOR i IN 1 .. v_keys.COUNT LOOP
      SELECT COUNT(*) INTO v_cnt FROM admin_scope
       WHERE UPPER(table_name) = UPPER(TRIM(p_table))
         AND UPPER(column_name) = UPPER(v_keys(i))
         AND can_insert = 'Y';
      IF v_cnt = 0 THEN pkg_errors.raise_app('E023'); END IF;
    END LOOP;
    check_edit_limit;
    pkg_trg_util.g_contribution_id := NULL;
    pkg_trg_util.g_event_type := 'INSERT';
    pkg_trg_util.g_note := p_note;
    v_key := pkg_rowops.insert_row(p_table, p_payload, 'ADMIN', 'ADMIN_ADDED');
    pkg_trg_util.g_contribution_id := NULL;
    pkg_trg_util.g_event_type := NULL;
    pkg_trg_util.g_note := NULL;

    j.put('status', 'OK');
    j.put('table', LOWER(TRIM(p_table)));
    j.put('row_key', v_key);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_add; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_add; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END add_row;

  FUNCTION history(p_table IN VARCHAR2 DEFAULT NULL, p_row_key IN VARCHAR2 DEFAULT NULL,
                   p_limit IN NUMBER DEFAULT 20) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'history';
    v_req NUMBER;
    v_lim PLS_INTEGER := LEAST(GREATEST(NVL(TRUNC(p_limit), 20), 1), 100);
    v_table VARCHAR2(30) := UPPER(TRIM(p_table));
    v_row VARCHAR2(200) := TRIM(p_row_key);
    j JSON_OBJECT_T := JSON_OBJECT_T();
    arr JSON_ARRAY_T := JSON_ARRAY_T();
    o JSON_OBJECT_T;
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(NULL, c_tool, NULL);
    FOR r IN (SELECT * FROM change_history
               WHERE (v_table IS NULL OR UPPER(table_name) = v_table)
                 AND (v_row IS NULL OR UPPER(row_key) = UPPER(v_row))
               ORDER BY changed_at DESC, history_id DESC
               FETCH FIRST v_lim ROWS ONLY) LOOP
      o := JSON_OBJECT_T();
      pkg_rowops.put_s(o, 'changed_at', pkg_rowops.ts_text(r.changed_at));
      pkg_rowops.put_s(o, 'actor', r.actor);
      pkg_rowops.put_s(o, 'role', r.actor_role);
      pkg_rowops.put_s(o, 'event', r.event_type);
      pkg_rowops.put_s(o, 'table', LOWER(r.table_name));
      pkg_rowops.put_s(o, 'row_key', r.row_key);
      pkg_rowops.put_s(o, 'column', LOWER(r.column_name));
      pkg_rowops.put_s(o, 'old_value', r.old_value);
      pkg_rowops.put_s(o, 'new_value', r.new_value);
      pkg_rowops.put_n(o, 'contribution_id', r.contribution_id);
      pkg_rowops.put_s(o, 'note', r.note);
      arr.append(o);
    END LOOP;
    j.put('status', 'OK');
    j.put('items', arr);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END history;

  FUNCTION overview RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'overview';
    v_req NUMBER;
    v_pending NUMBER;
    v_approved NUMBER;
    v_rejected NUMBER;
    v_applied NUMBER;
    v_edits NUMBER;
    j JSON_OBJECT_T := JSON_OBJECT_T();
    v_text CLOB;
  BEGIN
    pkg_session.require_admin;
    v_req := pkg_errors.log_start(NULL, c_tool, NULL);
    SELECT COUNT(*) INTO v_pending FROM contribution WHERE status = 'PENDING';
    SELECT COUNT(*) INTO v_approved FROM contribution WHERE status = 'APPROVED';
    SELECT COUNT(*) INTO v_rejected FROM contribution WHERE status = 'REJECTED';
    SELECT COUNT(*) INTO v_applied FROM contribution WHERE applied = 'Y';
    SELECT COUNT(*) INTO v_edits FROM change_history
     WHERE event_type = 'ADMIN_EDIT'
       AND changed_at >= SYSTIMESTAMP - INTERVAL '1' HOUR;
    j.put('status', 'OK');
    j.put('pending', v_pending);
    j.put('approved', v_approved);
    j.put('rejected', v_rejected);
    j.put('applied_unverified', v_applied);
    j.put('edits_last_hour', v_edits);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
    WHEN OTHERS THEN
      RETURN pkg_rowops.fail(v_req, SQLCODE, SQLERRM, SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000));
  END overview;

END pkg_admin;
/
SHOW ERRORS
