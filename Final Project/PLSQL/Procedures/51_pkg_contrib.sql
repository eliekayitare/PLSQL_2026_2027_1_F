SET DEFINE OFF
-- 51_pkg_contrib.sql
-- PKG_ROWOPS : internal helper for the procedures of step 5 (NO grant to any role, so no outside caller can use it).
-- PKG_CONTRIB: guest side (submit, list_mine, list_tables).
-- Names of tables and columns are always compared in upper case, so callers may type upper or lower case.
CREATE OR REPLACE PACKAGE pkg_rowops AS
  FUNCTION app_code_for(p_sqlcode IN NUMBER) RETURN VARCHAR2;
  FUNCTION fail(p_req IN NUMBER, p_sqlcode IN NUMBER, p_sqlerrm IN VARCHAR2, p_backtrace IN VARCHAR2) RETURN CLOB;
  PROCEDURE put_s(o IN OUT NOCOPY JSON_OBJECT_T, p_key IN VARCHAR2, p_val IN VARCHAR2);
  PROCEDURE put_n(o IN OUT NOCOPY JSON_OBJECT_T, p_key IN VARCHAR2, p_val IN NUMBER);
  PROCEDURE put_b(o IN OUT NOCOPY JSON_OBJECT_T, p_key IN VARCHAR2, p_val IN BOOLEAN);
  FUNCTION ts_text(p_ts IN TIMESTAMP) RETURN VARCHAR2;
  FUNCTION has_tag_column(p_table IN VARCHAR2) RETURN BOOLEAN;
  PROCEDURE check_generic(p_table IN VARCHAR2, p_column IN VARCHAR2, p_value IN VARCHAR2);
  FUNCTION insert_row(p_table IN VARCHAR2, p_payload IN CLOB, p_mode IN VARCHAR2,
                      p_tag IN VARCHAR2 DEFAULT NULL) RETURN VARCHAR2;
  PROCEDURE update_col(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2,
                       p_value IN VARCHAR2, p_tag IN VARCHAR2 DEFAULT NULL);
  PROCEDURE delete_row(p_table IN VARCHAR2, p_row_key IN VARCHAR2);
END pkg_rowops;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_rowops AS
  TYPE t_flags IS TABLE OF BOOLEAN INDEX BY PLS_INTEGER;
  TYPE t_nums  IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE t_txts  IS TABLE OF VARCHAR2(4000) INDEX BY PLS_INTEGER;
  TYPE t_names IS TABLE OF VARCHAR2(130) INDEX BY PLS_INTEGER;
  c_num_regex CONSTANT VARCHAR2(60) := '^-?[0-9]{1,15}(\.[0-9]{1,6})?$';

  -- ---------- small helpers ----------
  FUNCTION app_code_for(p_sqlcode IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_sqlcode
             WHEN -1     THEN 'E025'
             WHEN -1400  THEN 'E018'
             WHEN -1401  THEN 'E018'
             WHEN -1438  THEN 'E018'
             WHEN -1722  THEN 'E018'
             WHEN -2290  THEN 'E018'
             WHEN -2291  THEN 'E018'
             WHEN -12899 THEN 'E018'
             ELSE NULL
           END;
  END app_code_for;

  -- builds the error answer for a caught exception and writes the request log
  FUNCTION fail(p_req IN NUMBER, p_sqlcode IN NUMBER, p_sqlerrm IN VARCHAR2, p_backtrace IN VARCHAR2) RETURN CLOB IS
    v_code VARCHAR2(10);
    v_int  VARCHAR2(4000);
    v_err  JSON_OBJECT_T;
    v_text CLOB;
  BEGIN
    IF p_sqlcode = -20001 THEN
      v_code := pkg_errors.code_of(p_sqlerrm);
    ELSE
      v_code := app_code_for(p_sqlcode);
      v_int := SUBSTR(p_sqlerrm, 1, 4000);
    END IF;
    IF v_code IS NULL THEN
      v_code := 'E011';
      v_int := SUBSTR(p_sqlerrm || ' | ' || p_backtrace, 1, 4000);
    END IF;
    v_err := pkg_errors.error_result(v_code, p_req);
    v_text := v_err.to_clob;
    pkg_errors.log_finish(p_req, 'ERROR', NULL, v_err.get_string('error_code'), v_int, v_text);
    RETURN v_text;
  END fail;

  PROCEDURE put_s(o IN OUT NOCOPY JSON_OBJECT_T, p_key IN VARCHAR2, p_val IN VARCHAR2) IS
  BEGIN
    IF p_val IS NULL THEN o.put_null(p_key); ELSE o.put(p_key, p_val); END IF;
  END put_s;

  PROCEDURE put_n(o IN OUT NOCOPY JSON_OBJECT_T, p_key IN VARCHAR2, p_val IN NUMBER) IS
  BEGIN
    IF p_val IS NULL THEN o.put_null(p_key); ELSE o.put(p_key, p_val); END IF;
  END put_n;

  PROCEDURE put_b(o IN OUT NOCOPY JSON_OBJECT_T, p_key IN VARCHAR2, p_val IN BOOLEAN) IS
  BEGIN
    IF p_val IS NULL THEN o.put_null(p_key); ELSE o.put(p_key, p_val); END IF;
  END put_b;

  FUNCTION ts_text(p_ts IN TIMESTAMP) RETURN VARCHAR2 IS
  BEGIN
    RETURN TO_CHAR(p_ts, 'YYYY-MM-DD"T"HH24:MI:SS');
  END ts_text;

  -- text with a decimal point to a number, whatever the session language is
  FUNCTION text_to_num(p_text IN VARCHAR2) RETURN NUMBER IS
    v_dec VARCHAR2(1) := SUBSTR(TO_CHAR(1.5), 2, 1);
  BEGIN
    RETURN TO_NUMBER(REPLACE(TRIM(p_text), '.', v_dec));
  END text_to_num;

  FUNCTION unsafe_text(p_text IN VARCHAR2) RETURN BOOLEAN IS
    l VARCHAR2(32767) := LOWER(p_text);
  BEGIN
    IF INSTR(l, '<') > 0 OR INSTR(l, '>') > 0 OR INSTR(l, '--') > 0 OR INSTR(l, '/*') > 0
       OR INSTR(l, 'http://') > 0 OR INSTR(l, 'https://') > 0 THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END unsafe_text;

  FUNCTION has_tag_column(p_table IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM user_tab_columns
     WHERE table_name = UPPER(TRIM(p_table)) AND column_name = 'SOURCE_TAG';
    RETURN v_cnt > 0;
  END has_tag_column;

  -- key columns: admin_table first, then contributable_table (both compared in upper case)
  FUNCTION key_columns_of(p_table IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(200);
  BEGIN
    BEGIN
      SELECT key_columns INTO v FROM admin_table WHERE UPPER(table_name) = UPPER(TRIM(p_table));
      RETURN v;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;
    BEGIN
      SELECT key_columns INTO v FROM contributable_table WHERE UPPER(table_name) = UPPER(TRIM(p_table));
      RETURN v;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;
    RETURN NULL;
  END key_columns_of;

  -- row key text (E9) to a WHERE clause whose binds are named :b<p_first> and following
  PROCEDURE build_where(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_first IN PLS_INTEGER,
                        o_tab OUT VARCHAR2, o_where OUT VARCHAR2,
                        o_v1 OUT VARCHAR2, o_v2 OUT VARCHAR2, o_n OUT PLS_INTEGER) IS
    v_cols  VARCHAR2(200);
    v_kc    VARCHAR2(60);
    v_pair  VARCHAR2(400);
    v_pos   PLS_INTEGER;
    v_name  VARCHAR2(60);
    v_val   VARCHAR2(200);
    v_found BOOLEAN;
    v_np    PLS_INTEGER;
  BEGIN
    v_cols := key_columns_of(p_table);
    IF v_cols IS NULL THEN pkg_errors.raise_app('E016'); END IF;
    IF p_row_key IS NULL OR INSTR(p_row_key, '=') = 0 THEN pkg_errors.raise_app('E022'); END IF;
    o_tab := DBMS_ASSERT.ENQUOTE_NAME(UPPER(TRIM(p_table)));
    o_n := REGEXP_COUNT(v_cols, ',') + 1;
    v_np := REGEXP_COUNT(p_row_key, ';') + 1;
    IF o_n > 2 OR v_np <> o_n THEN pkg_errors.raise_app('E022'); END IF;
    o_where := ' WHERE ';
    FOR i IN 1 .. o_n LOOP
      v_kc := TRIM(REGEXP_SUBSTR(v_cols, '[^,]+', 1, i));
      v_found := FALSE;
      FOR j IN 1 .. v_np LOOP
        v_pair := REGEXP_SUBSTR(p_row_key, '[^;]+', 1, j);
        v_pos := INSTR(v_pair, '=');
        IF v_pos > 1 THEN
          v_name := TRIM(SUBSTR(v_pair, 1, v_pos - 1));
          v_val := TRIM(SUBSTR(v_pair, v_pos + 1));
          IF UPPER(v_name) = UPPER(v_kc) THEN
            v_found := TRUE;
            IF i = 1 THEN o_v1 := v_val; ELSE o_v2 := v_val; END IF;
          END IF;
        END IF;
      END LOOP;
      IF NOT v_found THEN pkg_errors.raise_app('E022'); END IF;
      IF i > 1 THEN o_where := o_where || ' AND '; END IF;
      o_where := o_where || DBMS_ASSERT.ENQUOTE_NAME(UPPER(DBMS_ASSERT.SIMPLE_SQL_NAME(v_kc)))
                         || ' = :b' || TO_CHAR(p_first + i - 1);
    END LOOP;
  END build_where;

  -- runs one DML text with binds :b1 .. :bN (numbers or text) and returns the number of rows
  FUNCTION exec_binds(p_sql IN VARCHAR2, p_n IN PLS_INTEGER, p_isnum IN t_flags,
                      p_num IN t_nums, p_txt IN t_txts) RETURN NUMBER IS
    c      INTEGER;
    v_rows INTEGER;
  BEGIN
    c := DBMS_SQL.OPEN_CURSOR;
    BEGIN
      DBMS_SQL.PARSE(c, p_sql, DBMS_SQL.NATIVE);
      FOR i IN 1 .. p_n LOOP
        IF p_isnum(i) THEN
          DBMS_SQL.BIND_VARIABLE(c, ':b' || TO_CHAR(i), p_num(i));
        ELSE
          DBMS_SQL.BIND_VARIABLE(c, ':b' || TO_CHAR(i), p_txt(i));
        END IF;
      END LOOP;
      v_rows := DBMS_SQL.EXECUTE(c);
    EXCEPTION
      WHEN OTHERS THEN
        IF DBMS_SQL.IS_OPEN(c) THEN DBMS_SQL.CLOSE_CURSOR(c); END IF;
        RAISE;
    END;
    DBMS_SQL.CLOSE_CURSOR(c);
    RETURN v_rows;
  END exec_binds;

  -- ---------- public: generic value check (columns that are not in contributable_column) ----------
  PROCEDURE check_generic(p_table IN VARCHAR2, p_column IN VARCHAR2, p_value IN VARCHAR2) IS
    v_type user_tab_columns.data_type%TYPE;
    v_len  user_tab_columns.char_length%TYPE;
  BEGIN
    BEGIN
      SELECT data_type, char_length INTO v_type, v_len FROM user_tab_columns
       WHERE table_name = UPPER(TRIM(p_table)) AND column_name = UPPER(TRIM(p_column));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
    END;
    IF p_value IS NULL OR TRIM(p_value) IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    IF v_type = 'NUMBER' THEN
      IF REGEXP_INSTR(TRIM(p_value), c_num_regex) = 0 THEN pkg_errors.raise_app('E018'); END IF;
    ELSIF v_type IN ('VARCHAR2', 'CHAR') THEN
      IF LENGTH(p_value) > v_len OR unsafe_text(p_value) THEN pkg_errors.raise_app('E018'); END IF;
    ELSE
      pkg_errors.raise_app('E018');
    END IF;
  END check_generic;

  -- ---------- public: insert one row from a JSON payload; returns the row key text ----------
  -- p_mode CONTRIB: columns must be in contributable_column. p_mode ADMIN: columns must be in admin_scope
  -- with can_insert Y, and every value is checked. Defaults per E10 (the triggers fill the rest).
  FUNCTION insert_row(p_table IN VARCHAR2, p_payload IN CLOB, p_mode IN VARCHAR2,
                      p_tag IN VARCHAR2 DEFAULT NULL) RETURN VARCHAR2 IS
    v_t     VARCHAR2(30) := UPPER(TRIM(p_table));
    v_obj   JSON_OBJECT_T;
    v_keys  JSON_KEY_LIST;
    v_el    JSON_ELEMENT_T;
    v_cols  t_names;
    v_isnum t_flags;
    v_num   t_nums;
    v_txt   t_txts;
    n       PLS_INTEGER := 0;
    v_key   VARCHAR2(130);
    v_col   VARCHAR2(130);
    v_type  user_tab_columns.data_type%TYPE;
    v_s     VARCHAR2(4000);
    v_cnt   NUMBER;
    v_sql   VARCHAR2(4000);
    v_names VARCHAR2(4000);
    v_marks VARCHAR2(4000);
    v_rows  NUMBER;
    v_kc    VARCHAR2(200);
    v_kn    VARCHAR2(60);
    v_rk    VARCHAR2(200);
    v_val   VARCHAR2(1000);

    FUNCTION find_col(p_quoted IN VARCHAR2) RETURN PLS_INTEGER IS
    BEGIN
      FOR i IN 1 .. n LOOP
        IF v_cols(i) = p_quoted THEN RETURN i; END IF;
      END LOOP;
      RETURN 0;
    END find_col;
  BEGIN
    IF key_columns_of(p_table) IS NULL THEN pkg_errors.raise_app('E016'); END IF;
    IF p_payload IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    BEGIN
      v_obj := JSON_OBJECT_T.parse(p_payload);
    EXCEPTION
      WHEN OTHERS THEN pkg_errors.raise_app('E018');
    END;
    v_keys := v_obj.get_keys;
    IF v_keys IS NULL OR v_keys.COUNT = 0 THEN pkg_errors.raise_app('E018'); END IF;
    FOR i IN 1 .. v_keys.COUNT LOOP
      v_key := v_keys(i);
      IF UPPER(p_mode) = 'ADMIN' THEN
        BEGIN
          SELECT column_name INTO v_col FROM admin_scope
           WHERE UPPER(table_name) = v_t AND UPPER(column_name) = UPPER(v_key) AND can_insert = 'Y';
        EXCEPTION
          WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E023');
        END;
      ELSE
        BEGIN
          SELECT column_name INTO v_col FROM contributable_column
           WHERE UPPER(table_name) = v_t AND UPPER(column_name) = UPPER(v_key);
        EXCEPTION
          WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
        END;
      END IF;
      BEGIN
        SELECT data_type INTO v_type FROM user_tab_columns
         WHERE table_name = v_t AND column_name = UPPER(v_col);
      EXCEPTION
        WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
      END;
      v_el := v_obj.get(v_key);
      IF v_el IS NULL THEN pkg_errors.raise_app('E018'); END IF;
      IF NOT (v_el.is_string OR v_el.is_number) THEN pkg_errors.raise_app('E018'); END IF;
      n := n + 1;
      v_cols(n) := DBMS_ASSERT.ENQUOTE_NAME(UPPER(DBMS_ASSERT.SIMPLE_SQL_NAME(v_col)));
      IF v_type = 'NUMBER' THEN
        v_isnum(n) := TRUE;
        IF v_el.is_number THEN
          v_num(n) := v_obj.get_number(v_key);
        ELSE
          v_s := TRIM(v_obj.get_string(v_key));
          IF REGEXP_INSTR(v_s, c_num_regex) = 0 THEN pkg_errors.raise_app('E018'); END IF;
          v_num(n) := text_to_num(v_s);
        END IF;
        v_val := pkg_trg_util.num_text(v_num(n));
      ELSE
        v_isnum(n) := FALSE;
        IF NOT v_el.is_string THEN pkg_errors.raise_app('E018'); END IF;
        v_txt(n) := v_obj.get_string(v_key);
        v_val := v_txt(n);
      END IF;
      IF UPPER(p_mode) = 'ADMIN' THEN
        SELECT COUNT(*) INTO v_cnt FROM contributable_column
         WHERE UPPER(table_name) = v_t AND UPPER(column_name) = UPPER(v_col);
        IF v_cnt > 0 THEN
          pkg_trg_util.validate_value(v_t, v_col, v_val);
        ELSE
          check_generic(v_t, v_col, v_val);
        END IF;
      END IF;
    END LOOP;
    -- defaults and generated keys (E10); the triggers fill the other defaults
    IF v_t = 'SECTOR_ZONE' AND find_col('"IS_DOMINANT"') = 0 THEN
      n := n + 1; v_cols(n) := '"IS_DOMINANT"'; v_isnum(n) := FALSE; v_txt(n) := 'N';
    END IF;
    IF v_t = 'SECTOR_ALIAS' AND find_col('"ALIAS_ID"') = 0 THEN
      n := n + 1; v_cols(n) := '"ALIAS_ID"'; v_isnum(n) := TRUE; v_num(n) := seq_sector_alias_id.NEXTVAL;
    END IF;
    IF v_t = 'ACTIVITY' AND find_col('"ACTIVITY_ID"') = 0 THEN
      n := n + 1; v_cols(n) := '"ACTIVITY_ID"'; v_isnum(n) := FALSE; v_txt(n) := 'A' || TO_CHAR(seq_activity_guest.NEXTVAL);
    END IF;
    IF p_tag IS NOT NULL AND has_tag_column(v_t) AND find_col('"SOURCE_TAG"') = 0 THEN
      n := n + 1; v_cols(n) := '"SOURCE_TAG"'; v_isnum(n) := FALSE; v_txt(n) := p_tag;
    END IF;
    FOR i IN 1 .. n LOOP
      IF i > 1 THEN v_names := v_names || ', '; v_marks := v_marks || ', '; END IF;
      v_names := v_names || v_cols(i);
      v_marks := v_marks || ':b' || TO_CHAR(i);
    END LOOP;
    v_sql := 'INSERT INTO ' || DBMS_ASSERT.ENQUOTE_NAME(v_t) || ' (' || v_names || ') VALUES (' || v_marks || ')';
    v_rows := exec_binds(v_sql, n, v_isnum, v_num, v_txt);
    -- row key text
    v_kc := key_columns_of(p_table);
    FOR i IN 1 .. REGEXP_COUNT(v_kc, ',') + 1 LOOP
      v_kn := TRIM(REGEXP_SUBSTR(v_kc, '[^,]+', 1, i));
      v_val := NULL;
      FOR j IN 1 .. n LOOP
        IF v_cols(j) = DBMS_ASSERT.ENQUOTE_NAME(UPPER(v_kn)) THEN
          IF v_isnum(j) THEN v_val := pkg_trg_util.num_text(v_num(j)); ELSE v_val := v_txt(j); END IF;
        END IF;
      END LOOP;
      IF i > 1 THEN v_rk := v_rk || ';'; END IF;
      v_rk := v_rk || LOWER(v_kn) || '=' || v_val;
    END LOOP;
    RETURN SUBSTR(v_rk, 1, 200);
  END insert_row;

  -- ---------- public: change one column of one row (and optionally the tag) ----------
  PROCEDURE update_col(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2,
                       p_value IN VARCHAR2, p_tag IN VARCHAR2 DEFAULT NULL) IS
    v_tab   VARCHAR2(100);
    v_where VARCHAR2(500);
    v1      VARCHAR2(200);
    v2      VARCHAR2(200);
    n       PLS_INTEGER;
    k       PLS_INTEGER := 1;
    v_type  user_tab_columns.data_type%TYPE;
    v_col   VARCHAR2(100);
    v_sql   VARCHAR2(2000);
    v_isnum t_flags;
    v_num   t_nums;
    v_txt   t_txts;
    v_rows  NUMBER;
    v_tag   BOOLEAN := FALSE;
  BEGIN
    BEGIN
      SELECT data_type INTO v_type FROM user_tab_columns
       WHERE table_name = UPPER(TRIM(p_table)) AND column_name = UPPER(TRIM(p_column));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
    END;
    v_col := DBMS_ASSERT.ENQUOTE_NAME(UPPER(DBMS_ASSERT.SIMPLE_SQL_NAME(TRIM(p_column))));
    IF p_tag IS NOT NULL AND has_tag_column(p_table) AND UPPER(TRIM(p_column)) <> 'SOURCE_TAG' THEN
      v_tag := TRUE;
      k := 2;
    END IF;
    build_where(p_table, p_row_key, k + 1, v_tab, v_where, v1, v2, n);
    IF v_type = 'NUMBER' THEN
      IF p_value IS NULL OR REGEXP_INSTR(TRIM(p_value), c_num_regex) = 0 THEN pkg_errors.raise_app('E018'); END IF;
      v_isnum(1) := TRUE;
      v_num(1) := text_to_num(p_value);
    ELSE
      v_isnum(1) := FALSE;
      v_txt(1) := p_value;
    END IF;
    v_sql := 'UPDATE ' || v_tab || ' SET ' || v_col || ' = :b1';
    IF v_tag THEN
      v_isnum(2) := FALSE;
      v_txt(2) := p_tag;
      v_sql := v_sql || ', "SOURCE_TAG" = :b2';
    END IF;
    v_sql := v_sql || v_where;
    v_isnum(k + 1) := FALSE;
    v_txt(k + 1) := v1;
    IF n = 2 THEN
      v_isnum(k + 2) := FALSE;
      v_txt(k + 2) := v2;
    END IF;
    v_rows := exec_binds(v_sql, k + n, v_isnum, v_num, v_txt);
    IF v_rows = 0 THEN pkg_errors.raise_app('E022'); END IF;
  END update_col;

  PROCEDURE delete_row(p_table IN VARCHAR2, p_row_key IN VARCHAR2) IS
    v_tab   VARCHAR2(100);
    v_where VARCHAR2(500);
    v1      VARCHAR2(200);
    v2      VARCHAR2(200);
    n       PLS_INTEGER;
    v_isnum t_flags;
    v_num   t_nums;
    v_txt   t_txts;
    v_rows  NUMBER;
  BEGIN
    build_where(p_table, p_row_key, 1, v_tab, v_where, v1, v2, n);
    v_isnum(1) := FALSE;
    v_txt(1) := v1;
    IF n = 2 THEN
      v_isnum(2) := FALSE;
      v_txt(2) := v2;
    END IF;
    v_rows := exec_binds('DELETE FROM ' || v_tab || v_where, n, v_isnum, v_num, v_txt);
  END delete_row;

END pkg_rowops;
/
SHOW ERRORS
-- ======================================================================================
CREATE OR REPLACE PACKAGE pkg_contrib AS
  FUNCTION submit(p_table IN VARCHAR2, p_kind IN VARCHAR2, p_row_key IN VARCHAR2 DEFAULT NULL,
                  p_column IN VARCHAR2 DEFAULT NULL, p_new_value IN VARCHAR2 DEFAULT NULL,
                  p_payload IN CLOB DEFAULT NULL, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION list_mine(p_limit IN NUMBER DEFAULT 20, p_table IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION list_tables RETURN CLOB;
END pkg_contrib;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_contrib AS

  FUNCTION submit(p_table IN VARCHAR2, p_kind IN VARCHAR2, p_row_key IN VARCHAR2 DEFAULT NULL,
                  p_column IN VARCHAR2 DEFAULT NULL, p_new_value IN VARCHAR2 DEFAULT NULL,
                  p_payload IN CLOB DEFAULT NULL, p_note IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'submit';
    v_req    NUMBER;
    v_params JSON_OBJECT_T := JSON_OBJECT_T();
    v_tab    contributable_table.table_name%TYPE;
    v_aff    contributable_table.new_row_affects_verdict%TYPE;
    v_kind   VARCHAR2(12);
    v_apply  BOOLEAN := FALSE;
    v_applied VARCHAR2(1);
    v_cid    NUMBER;
    v_key    VARCHAR2(200);
    v_pay    CLOB;
    j        JSON_OBJECT_T := JSON_OBJECT_T();
    v_text   CLOB;
    v_sqlcode NUMBER;
    v_msg    VARCHAR2(4000);
    v_bt     VARCHAR2(4000);
  BEGIN
    pkg_rowops.put_s(v_params, 'table', p_table);
    pkg_rowops.put_s(v_params, 'kind', p_kind);
    pkg_rowops.put_s(v_params, 'row_key', p_row_key);
    pkg_rowops.put_s(v_params, 'column', p_column);
    v_req := pkg_errors.log_start(p_note, c_tool, v_params.to_string);
    SAVEPOINT sp_submit;
    IF LENGTH(p_new_value) > 1000 OR LENGTH(p_note) > 500 OR LENGTH(p_row_key) > 200 THEN
      pkg_errors.raise_app('E018');
    END IF;
    v_kind := UPPER(TRIM(p_kind));
    BEGIN
      SELECT table_name, new_row_affects_verdict INTO v_tab, v_aff
        FROM contributable_table WHERE UPPER(table_name) = UPPER(TRIM(p_table));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E016');
    END;
    IF v_kind = 'NEW_ROW' THEN
      v_pay := p_payload;
      IF v_aff = 'N' THEN v_apply := TRUE; END IF;
    END IF;
    -- the triggers validate and fill; an invalid contribution raises a coded error here
    IF v_apply THEN
      v_applied := 'Y';
    ELSE
      v_applied := 'N';
    END IF;

    INSERT INTO contribution (table_name, kind, row_key, column_name, new_value, payload_json, note, applied)
    VALUES (v_tab, v_kind, p_row_key, p_column, p_new_value, v_pay, p_note, v_applied)
    RETURNING contribution_id INTO v_cid;
    IF v_apply THEN
      pkg_trg_util.g_contribution_id := v_cid;
      v_key := pkg_rowops.insert_row(v_tab, p_payload, 'CONTRIB', NULL);
      pkg_trg_util.g_contribution_id := NULL;
      UPDATE contribution SET applied_at = SYSTIMESTAMP, applied_row_key = v_key
       WHERE contribution_id = v_cid;
    END IF;
    j.put('status', 'OK');
    j.put('contribution_id', v_cid);
    j.put('tag', 'GUEST_UNVERIFIED');
    j.put('applied', v_apply);
    j.put('published', v_apply);
    IF v_apply THEN
      j.put('message', 'Published, marked as from a visitor and not verified.');
    ELSE
      j.put('message', 'Sent for review. It will not change answers until an administrator approves it.');
    END IF;
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_sqlcode := SQLCODE;
      v_msg := SQLERRM;
      v_bt := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000);
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_submit; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, v_sqlcode, v_msg, v_bt);
    WHEN OTHERS THEN
      v_sqlcode := SQLCODE;
      v_msg := SQLERRM;
      v_bt := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000);
      pkg_trg_util.g_contribution_id := NULL;
      pkg_trg_util.g_event_type := NULL;
      pkg_trg_util.g_note := NULL;
      BEGIN ROLLBACK TO SAVEPOINT sp_submit; EXCEPTION WHEN OTHERS THEN NULL; END;
      RETURN pkg_rowops.fail(v_req, v_sqlcode, v_msg, v_bt);
  END submit;

  FUNCTION list_mine(p_limit IN NUMBER DEFAULT 20, p_table IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'list_mine';
    v_req    NUMBER;
    v_lim    PLS_INTEGER := LEAST(GREATEST(NVL(TRUNC(p_limit), 20), 1), 50);
    v_filter VARCHAR2(30) := UPPER(TRIM(p_table));
    v_actor  VARCHAR2(200);
    j        JSON_OBJECT_T := JSON_OBJECT_T();
    o        JSON_OBJECT_T;
    arr      JSON_ARRAY_T := JSON_ARRAY_T();
    v_text   CLOB;
    v_sqlcode NUMBER;
    v_msg    VARCHAR2(4000);
    v_bt     VARCHAR2(4000);
  BEGIN
    v_req := pkg_errors.log_start(NULL, c_tool, NULL);
    v_actor := SUBSTR(pkg_trg_util.actor, 1, 100);
    FOR r IN (SELECT contribution_id, table_name, kind, row_key, column_name, new_value, status,
                     applied, submitted_at, review_note
                FROM contribution
               WHERE submitted_by = v_actor
                 AND (v_filter IS NULL OR UPPER(table_name) = v_filter)
               ORDER BY contribution_id DESC
               FETCH FIRST v_lim ROWS ONLY) LOOP
      o := JSON_OBJECT_T();
      pkg_rowops.put_n(o, 'contribution_id', r.contribution_id);
      pkg_rowops.put_s(o, 'table', LOWER(r.table_name));
      pkg_rowops.put_s(o, 'kind', r.kind);
      pkg_rowops.put_s(o, 'row_key', r.row_key);
      pkg_rowops.put_s(o, 'column', LOWER(r.column_name));
      pkg_rowops.put_s(o, 'new_value', r.new_value);
      pkg_rowops.put_s(o, 'status', r.status);
      pkg_rowops.put_b(o, 'applied', r.applied = 'Y');
      pkg_rowops.put_s(o, 'submitted_at', pkg_rowops.ts_text(r.submitted_at));
      pkg_rowops.put_s(o, 'review_note', r.review_note);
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
      v_sqlcode := SQLCODE;
      v_msg := SQLERRM;
      v_bt := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000);
      RETURN pkg_rowops.fail(v_req, v_sqlcode, v_msg, v_bt);
    WHEN OTHERS THEN
      v_sqlcode := SQLCODE;
      v_msg := SQLERRM;
      v_bt := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000);
      RETURN pkg_rowops.fail(v_req, v_sqlcode, v_msg, v_bt);
  END list_mine;

  FUNCTION list_tables RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'list_tables';
    v_req   NUMBER;
    j       JSON_OBJECT_T := JSON_OBJECT_T();
    o       JSON_OBJECT_T;
    oc      JSON_OBJECT_T;
    arr     JSON_ARRAY_T := JSON_ARRAY_T();
    cols    JSON_ARRAY_T;
    allowed JSON_ARRAY_T;
    v_item  VARCHAR2(1000);
    v_text  CLOB;
    v_sqlcode NUMBER;
    v_msg   VARCHAR2(4000);
    v_bt    VARCHAR2(4000);
  BEGIN
    v_req := pkg_errors.log_start(NULL, c_tool, NULL);
    FOR t IN (SELECT table_name, label, key_columns, allow_new_row
                FROM contributable_table ORDER BY table_name) LOOP
      o := JSON_OBJECT_T();
      pkg_rowops.put_s(o, 'table_name', LOWER(t.table_name));
      pkg_rowops.put_s(o, 'label', t.label);
      pkg_rowops.put_b(o, 'allow_new_row', t.allow_new_row = 'Y');
      pkg_rowops.put_s(o, 'key_columns', t.key_columns);
      cols := JSON_ARRAY_T();
      FOR c IN (SELECT column_name, label, data_type, min_value, max_value, max_length,
                       allowed_values, required_on_new
                  FROM contributable_column
                 WHERE table_name = t.table_name
                 ORDER BY column_name) LOOP
        oc := JSON_OBJECT_T();
        pkg_rowops.put_s(oc, 'column_name', LOWER(c.column_name));
        pkg_rowops.put_s(oc, 'label', c.label);
        pkg_rowops.put_s(oc, 'data_type', c.data_type);
        pkg_rowops.put_n(oc, 'min_value', c.min_value);
        pkg_rowops.put_n(oc, 'max_value', c.max_value);
        pkg_rowops.put_n(oc, 'max_length', c.max_length);
        allowed := JSON_ARRAY_T();
        IF c.allowed_values IS NOT NULL THEN
          FOR k IN 1 .. REGEXP_COUNT(c.allowed_values, '\|') + 1 LOOP
            v_item := REGEXP_SUBSTR(c.allowed_values, '[^|]+', 1, k);
            IF v_item IS NOT NULL THEN allowed.append(v_item); END IF;
          END LOOP;
        END IF;
        oc.put('allowed_values', allowed);
        pkg_rowops.put_b(oc, 'required_on_new', c.required_on_new = 'Y');
        cols.append(oc);
      END LOOP;
      o.put('columns', cols);
      arr.append(o);
    END LOOP;
    j.put('status', 'OK');
    j.put('tables', arr);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', NULL, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_sqlcode := SQLCODE;
      v_msg := SQLERRM;
      v_bt := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000);
      RETURN pkg_rowops.fail(v_req, v_sqlcode, v_msg, v_bt);
    WHEN OTHERS THEN
      v_sqlcode := SQLCODE;
      v_msg := SQLERRM;
      v_bt := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 3000);
      RETURN pkg_rowops.fail(v_req, v_sqlcode, v_msg, v_bt);
  END list_tables;

END pkg_contrib;
/
SHOW ERRORS