SET DEFINE OFF
-- PKG_TRG_UTIL: shared helpers for the triggers (step 4) and the procedures (step 5).
-- Definer rights (default). Package variables g_* are set by procedures before DML and reset after.
CREATE OR REPLACE PACKAGE pkg_trg_util AS
  g_contribution_id NUMBER;
  g_event_type      VARCHAR2(12);
  g_note            VARCHAR2(500);
  FUNCTION is_system RETURN BOOLEAN;
  FUNCTION actor RETURN VARCHAR2;
  FUNCTION actor_role RETURN VARCHAR2;
  FUNCTION setting(p_name IN VARCHAR2) RETURN NUMBER;
  FUNCTION num_text(p_num IN NUMBER) RETURN VARCHAR2;
  PROCEDURE write_history(p_event IN VARCHAR2, p_table IN VARCHAR2, p_row_key IN VARCHAR2,
                          p_column IN VARCHAR2, p_old IN VARCHAR2, p_new IN VARCHAR2,
                          p_contribution_id IN NUMBER, p_note IN VARCHAR2);
  PROCEDURE audit_insert(p_table IN VARCHAR2, p_row_key IN VARCHAR2);
  PROCEDURE audit_update(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2,
                         p_old IN VARCHAR2, p_new IN VARCHAR2);
  PROCEDURE audit_delete(p_table IN VARCHAR2, p_row_key IN VARCHAR2);
  PROCEDURE check_free_text(p_text IN VARCHAR2);
  PROCEDURE validate_value(p_table IN VARCHAR2, p_column IN VARCHAR2, p_value IN VARCHAR2);
  PROCEDURE validate_new_row(p_table IN VARCHAR2, p_payload IN CLOB);
  PROCEDURE check_target_row(p_table IN VARCHAR2, p_row_key IN VARCHAR2);
  FUNCTION current_value(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2) RETURN VARCHAR2;
END pkg_trg_util;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_trg_util AS

  -- ---------- private helpers ----------
  FUNCTION is_free_text(p_column IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    IF LOWER(p_column) IN ('alias_text', 'activity_name', 'notes', 'load_profile', 'current_place_name') THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END is_free_text;

  -- text safety rule E11 (p_strict adds: at least 2 characters and at least one letter)
  FUNCTION bad_text(p_text IN VARCHAR2, p_strict IN BOOLEAN) RETURN BOOLEAN IS
    v VARCHAR2(32767) := TRIM(p_text);
    l VARCHAR2(32767) := LOWER(p_text);
  BEGIN
    IF p_strict THEN
      IF v IS NULL OR LENGTH(v) < 2 THEN RETURN TRUE; END IF;
      IF REGEXP_INSTR(v, '[[:alpha:]]') = 0 THEN RETURN TRUE; END IF;
    END IF;
    IF INSTR(l, '<') > 0 OR INSTR(l, '>') > 0 OR INSTR(l, '--') > 0 OR INSTR(l, '/*') > 0
       OR INSTR(l, 'http://') > 0 OR INSTR(l, 'https://') > 0 THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END bad_text;

  -- text to number without any dependence on NLS settings; NULL when not a plain number
  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER IS
    v     VARCHAR2(4000) := TRIM(p_text);
    v_neg BOOLEAN := FALSE;
    v_pos PLS_INTEGER;
    v_n   NUMBER;
    v_f   VARCHAR2(100);
  BEGIN
    IF v IS NULL THEN RETURN NULL; END IF;
    IF REGEXP_INSTR(v, '^-?[0-9]{1,15}(\.[0-9]{1,6})?$') = 0 THEN RETURN NULL; END IF;
    IF SUBSTR(v, 1, 1) = '-' THEN
      v_neg := TRUE;
      v := SUBSTR(v, 2);
    END IF;
    v_pos := INSTR(v, '.');
    IF v_pos = 0 THEN
      v_n := TO_NUMBER(v);
    ELSE
      v_f := SUBSTR(v, v_pos + 1);
      v_n := TO_NUMBER(SUBSTR(v, 1, v_pos - 1)) + TO_NUMBER(v_f) / POWER(10, LENGTH(v_f));
    END IF;
    IF v_neg THEN v_n := -v_n; END IF;
    RETURN v_n;
  END to_num;

  PROCEDURE check_range(p_min IN NUMBER, p_max IN NUMBER, p_n IN NUMBER) IS
  BEGIN
    IF p_min IS NOT NULL AND p_n < p_min THEN pkg_errors.raise_app('E018'); END IF;
    IF p_max IS NOT NULL AND p_n > p_max THEN pkg_errors.raise_app('E018'); END IF;
  END check_range;

  PROCEDURE check_text_rules(p_column IN VARCHAR2, p_max_len IN NUMBER,
                             p_allowed IN VARCHAR2, p_value IN VARCHAR2) IS
  BEGIN
    IF p_value IS NULL OR TRIM(p_value) IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    IF p_max_len IS NOT NULL AND LENGTH(p_value) > p_max_len THEN pkg_errors.raise_app('E018'); END IF;
    IF p_allowed IS NOT NULL THEN
      IF INSTR(p_value, '|') > 0 OR INSTR('|' || p_allowed || '|', '|' || p_value || '|') = 0 THEN
        pkg_errors.raise_app('E018');
      END IF;
    ELSIF bad_text(p_value, is_free_text(p_column)) THEN
      pkg_errors.raise_app('E018');
    END IF;
  END check_text_rules;

  -- key columns of a table: first contributable_table, else the fixed list of E9 (tracked tables)
  FUNCTION key_columns_of(p_table IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(200);
  BEGIN
    BEGIN
      SELECT key_columns INTO v FROM contributable_table WHERE UPPER(table_name) = UPPER(p_table);
      RETURN v;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;
    RETURN CASE UPPER(p_table)
             WHEN 'SECTOR_ALIAS'  THEN 'alias_id'
             WHEN 'ACTIVITY'      THEN 'activity_id'
             WHEN 'SECTOR_ZONE'   THEN 'sector_id,zone_code'
             WHEN 'SECTOR_ZONING' THEN 'sector_id'
             WHEN 'ZONE_RULE'     THEN 'rule_id'
             WHEN 'STATION'       THEN 'station_id'
             ELSE NULL
           END;
  END key_columns_of;

  -- parses a row key (E9) into a WHERE clause with bind positions :1 and :2
  PROCEDURE build_where(p_table IN VARCHAR2, p_row_key IN VARCHAR2,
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
    o_tab := DBMS_ASSERT.ENQUOTE_NAME(UPPER(p_table));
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
      o_where := o_where || DBMS_ASSERT.ENQUOTE_NAME(UPPER(DBMS_ASSERT.SIMPLE_SQL_NAME(v_kc))) || ' = :' || i;
    END LOOP;
  END build_where;

  -- ---------- public: session and settings ----------
  FUNCTION is_system RETURN BOOLEAN IS
  BEGIN
    IF SYS_CONTEXT('ADVISOR_CTX', 'ROLE') IS NULL
       AND SYS_CONTEXT('USERENV', 'SESSION_USER') = SYS_CONTEXT('USERENV', 'CURRENT_USER') THEN
      RETURN TRUE;
    END IF;
    RETURN FALSE;
  END is_system;

  FUNCTION actor RETURN VARCHAR2 IS
  BEGIN
    IF is_system THEN
      RETURN 'SYSTEM:' || SYS_CONTEXT('USERENV', 'SESSION_USER');
    END IF;
    RETURN pkg_session.get_actor;
  END actor;

  FUNCTION actor_role RETURN VARCHAR2 IS
  BEGIN
    IF is_system THEN RETURN 'SYSTEM'; END IF;
    IF pkg_session.is_admin THEN RETURN 'ADMIN'; END IF;
    RETURN 'GUEST';
  END actor_role;

  FUNCTION setting(p_name IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT setting_value INTO v FROM app_setting WHERE setting_name = p_name;
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END setting;

  -- number to text with a decimal point whatever the session language is (0.5 -> 0.5, 4 -> 4)
  FUNCTION num_text(p_num IN NUMBER) RETURN VARCHAR2 IS
    v VARCHAR2(60);
  BEGIN
    IF p_num IS NULL THEN RETURN NULL; END IF;
    v := TO_CHAR(p_num, 'FM999999999999999990D999999', 'NLS_NUMERIC_CHARACTERS=''.,''');
    IF INSTR(v, '#') > 0 THEN RETURN TO_CHAR(p_num); END IF;
    IF SUBSTR(v, -1) = '.' THEN v := SUBSTR(v, 1, LENGTH(v) - 1); END IF;
    RETURN v;
  END num_text;

  -- ---------- public: history ----------
  PROCEDURE write_history(p_event IN VARCHAR2, p_table IN VARCHAR2, p_row_key IN VARCHAR2,
                          p_column IN VARCHAR2, p_old IN VARCHAR2, p_new IN VARCHAR2,
                          p_contribution_id IN NUMBER, p_note IN VARCHAR2) IS
    v_actor VARCHAR2(200);
    v_role  VARCHAR2(10);
  BEGIN
    v_actor := actor;
    v_role := actor_role;
    INSERT INTO change_history (actor, actor_role, event_type, table_name, row_key, column_name,
                                old_value, new_value, contribution_id, note)
    VALUES (SUBSTR(v_actor, 1, 100), v_role, p_event, LOWER(SUBSTR(p_table, 1, 30)),
            SUBSTR(p_row_key, 1, 200), LOWER(SUBSTR(p_column, 1, 30)),
            SUBSTR(p_old, 1, 1000), SUBSTR(p_new, 1, 1000), p_contribution_id, SUBSTR(p_note, 1, 500));
  END write_history;

  PROCEDURE audit_insert(p_table IN VARCHAR2, p_row_key IN VARCHAR2) IS
  BEGIN
    write_history(NVL(g_event_type, 'INSERT'), p_table, p_row_key, NULL, NULL, p_row_key,
                  g_contribution_id, g_note);
  END audit_insert;

  PROCEDURE audit_update(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2,
                         p_old IN VARCHAR2, p_new IN VARCHAR2) IS
  BEGIN
    IF (p_old IS NULL AND p_new IS NULL) OR p_old = p_new THEN RETURN; END IF;
    write_history(NVL(g_event_type, 'UPDATE'), p_table, p_row_key, p_column, p_old, p_new,
                  g_contribution_id, g_note);
  END audit_update;

  PROCEDURE audit_delete(p_table IN VARCHAR2, p_row_key IN VARCHAR2) IS
  BEGIN
    write_history(NVL(g_event_type, 'DELETE'), p_table, p_row_key, NULL, p_row_key, NULL,
                  g_contribution_id, g_note);
  END audit_delete;

  -- ---------- public: validation ----------
  PROCEDURE check_free_text(p_text IN VARCHAR2) IS
  BEGIN
    IF bad_text(p_text, TRUE) THEN pkg_errors.raise_app('E018'); END IF;
  END check_free_text;

  PROCEDURE validate_value(p_table IN VARCHAR2, p_column IN VARCHAR2, p_value IN VARCHAR2) IS
    c     contributable_column%ROWTYPE;
    v_num NUMBER;
  BEGIN
    BEGIN
      SELECT * INTO c FROM contributable_column
       WHERE UPPER(table_name) = UPPER(p_table) AND UPPER(column_name) = UPPER(p_column);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
    END;
    IF p_value IS NULL OR TRIM(p_value) IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    IF c.data_type = 'NUMBER' THEN
      v_num := to_num(p_value);
      IF v_num IS NULL THEN pkg_errors.raise_app('E018'); END IF;
      check_range(c.min_value, c.max_value, v_num);
    ELSE
      check_text_rules(c.column_name, c.max_length, c.allowed_values, p_value);
    END IF;
  END validate_value;

  PROCEDURE validate_new_row(p_table IN VARCHAR2, p_payload IN CLOB) IS
    v_el    JSON_ELEMENT_T;
    v_el2   JSON_ELEMENT_T;
    v_obj   JSON_OBJECT_T;
    v_keys  JSON_KEY_LIST;
    v_tab   contributable_table.table_name%TYPE;
    c       contributable_column%ROWTYPE;
    v_num   NUMBER;
    v_cnt   NUMBER;
    v_found BOOLEAN;
    v_min   NUMBER;
    v_typ   NUMBER;
    v_peak  NUMBER;
  BEGIN
    IF p_payload IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    BEGIN
      SELECT table_name INTO v_tab FROM contributable_table WHERE UPPER(table_name) = UPPER(p_table);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E016');
    END;
    BEGIN
      v_el := JSON_ELEMENT_T.parse(p_payload);
    EXCEPTION
      WHEN OTHERS THEN pkg_errors.raise_app('E018');
    END;
    IF v_el IS NULL THEN pkg_errors.raise_app('E018'); END IF;
    IF NOT v_el.is_object THEN pkg_errors.raise_app('E018'); END IF;
    v_obj := TREAT(v_el AS JSON_OBJECT_T);
    v_keys := v_obj.get_keys;
    IF v_keys IS NULL OR v_keys.COUNT = 0 THEN pkg_errors.raise_app('E018'); END IF;
    FOR i IN 1 .. v_keys.COUNT LOOP
      BEGIN
        SELECT * INTO c FROM contributable_column
         WHERE UPPER(table_name) = UPPER(v_tab) AND UPPER(column_name) = UPPER(v_keys(i));
      EXCEPTION
        WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
      END;
      v_el2 := v_obj.get(v_keys(i));
      IF v_el2 IS NULL THEN pkg_errors.raise_app('E018'); END IF;
      IF NOT (v_el2.is_string OR v_el2.is_number) THEN pkg_errors.raise_app('E018'); END IF;
      IF c.data_type = 'NUMBER' THEN
        IF v_el2.is_number THEN
          v_num := v_obj.get_number(v_keys(i));
        ELSE
          v_num := to_num(v_obj.get_string(v_keys(i)));
        END IF;
        IF v_num IS NULL THEN pkg_errors.raise_app('E018'); END IF;
        check_range(c.min_value, c.max_value, v_num);
        IF UPPER(c.column_name) = 'SECTOR_ID' THEN
          SELECT COUNT(*) INTO v_cnt FROM sector WHERE sector_id = v_num;
          IF v_cnt = 0 THEN pkg_errors.raise_app('E018'); END IF;
        END IF;
        IF LOWER(c.column_name) = 'min_kw' THEN v_min := v_num;
        ELSIF LOWER(c.column_name) = 'typical_kw' THEN v_typ := v_num;
        ELSIF LOWER(c.column_name) = 'peak_kw' THEN v_peak := v_num;
        END IF;
      ELSE
        IF NOT v_el2.is_string THEN pkg_errors.raise_app('E018'); END IF;
        check_text_rules(c.column_name, c.max_length, c.allowed_values, v_obj.get_string(v_keys(i)));
      END IF;
    END LOOP;
    FOR r IN (SELECT column_name FROM contributable_column
               WHERE UPPER(table_name) = UPPER(v_tab) AND required_on_new = 'Y') LOOP
      v_found := FALSE;
      FOR i IN 1 .. v_keys.COUNT LOOP
        IF UPPER(v_keys(i)) = UPPER(r.column_name) THEN v_found := TRUE; END IF;
      END LOOP;
      IF NOT v_found THEN pkg_errors.raise_app('E018'); END IF;
    END LOOP;
    IF UPPER(v_tab) = 'ACTIVITY' AND v_min IS NOT NULL AND v_typ IS NOT NULL AND v_peak IS NOT NULL THEN
      IF v_min > v_typ OR v_typ > v_peak THEN pkg_errors.raise_app('E018'); END IF;
    END IF;
  END validate_new_row;

  PROCEDURE check_target_row(p_table IN VARCHAR2, p_row_key IN VARCHAR2) IS
    v_tab   VARCHAR2(100);
    v_where VARCHAR2(500);
    v1      VARCHAR2(200);
    v2      VARCHAR2(200);
    n       PLS_INTEGER;
    v_cnt   NUMBER := 0;
  BEGIN
    build_where(p_table, p_row_key, v_tab, v_where, v1, v2, n);
    BEGIN
      IF n = 1 THEN
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || v_tab || v_where INTO v_cnt USING v1;
      ELSE
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || v_tab || v_where INTO v_cnt USING v1, v2;
      END IF;
    EXCEPTION
      WHEN OTHERS THEN v_cnt := 0;
    END;
    IF NVL(v_cnt, 0) = 0 THEN pkg_errors.raise_app('E022'); END IF;
  END check_target_row;

  FUNCTION current_value(p_table IN VARCHAR2, p_row_key IN VARCHAR2, p_column IN VARCHAR2) RETURN VARCHAR2 IS
    v_tab   VARCHAR2(100);
    v_where VARCHAR2(500);
    v1      VARCHAR2(200);
    v2      VARCHAR2(200);
    n       PLS_INTEGER;
    v_cnt   NUMBER;
    v_type  user_tab_columns.data_type%TYPE;
    v_col   VARCHAR2(100);
    v_n     NUMBER;
    v_s     VARCHAR2(4000);
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM (SELECT column_name FROM contributable_column
             WHERE UPPER(table_name) = UPPER(p_table) AND UPPER(column_name) = UPPER(p_column)
            UNION ALL
            SELECT column_name FROM admin_scope
             WHERE UPPER(table_name) = UPPER(p_table) AND UPPER(column_name) = UPPER(p_column));
    IF v_cnt = 0 THEN pkg_errors.raise_app('E017'); END IF;
    build_where(p_table, p_row_key, v_tab, v_where, v1, v2, n);
    BEGIN
      SELECT data_type INTO v_type FROM user_tab_columns
       WHERE table_name = UPPER(p_table) AND column_name = UPPER(p_column);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
    END;
    v_col := DBMS_ASSERT.ENQUOTE_NAME(UPPER(DBMS_ASSERT.SIMPLE_SQL_NAME(p_column)));
    BEGIN
      IF v_type = 'NUMBER' THEN
        IF n = 1 THEN
          EXECUTE IMMEDIATE 'SELECT ' || v_col || ' FROM ' || v_tab || v_where INTO v_n USING v1;
        ELSE
          EXECUTE IMMEDIATE 'SELECT ' || v_col || ' FROM ' || v_tab || v_where INTO v_n USING v1, v2;
        END IF;
        RETURN SUBSTR(num_text(v_n), 1, 1000);
      ELSE
        IF n = 1 THEN
          EXECUTE IMMEDIATE 'SELECT ' || v_col || ' FROM ' || v_tab || v_where INTO v_s USING v1;
        ELSE
          EXECUTE IMMEDIATE 'SELECT ' || v_col || ' FROM ' || v_tab || v_where INTO v_s USING v1, v2;
        END IF;
        RETURN SUBSTR(v_s, 1, 1000);
      END IF;
    EXCEPTION
      WHEN OTHERS THEN pkg_errors.raise_app('E022');
    END;
    RETURN NULL;
  END current_value;

END pkg_trg_util;
/
SHOW ERRORS