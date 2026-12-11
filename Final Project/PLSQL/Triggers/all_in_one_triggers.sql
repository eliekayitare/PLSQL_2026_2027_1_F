SET DEFINE OFF
-- ===================================================================================
-- PART 40_new_objects.sql
-- ===================================================================================
BEGIN
  EXECUTE IMMEDIATE 'CREATE TABLE app_setting ('
    || 'setting_name VARCHAR2(60 CHAR) NOT NULL, '
    || 'setting_value NUMBER NOT NULL, '
    || 'description VARCHAR2(300 CHAR), '
    || 'CONSTRAINT pk_app_setting PRIMARY KEY (setting_name))';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_sector_alias_id START WITH 1000 INCREMENT BY 1 NOCACHE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_activity_guest START WITH 1001 INCREMENT BY 1 NOCACHE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
MERGE INTO app_setting t
USING (SELECT 'guest_submissions_per_hour' AS setting_name, 10 AS setting_value,
              'Most contributions one visitor may send in one hour' AS description FROM dual
       UNION ALL
       SELECT 'admin_edits_per_hour', 30,
              'Most edits one administrator may make in one hour' FROM dual) s
ON (t.setting_name = s.setting_name)
WHEN MATCHED THEN UPDATE SET t.setting_value = s.setting_value, t.description = s.description
WHEN NOT MATCHED THEN INSERT (setting_name, setting_value, description)
VALUES (s.setting_name, s.setting_value, s.description);
MERGE INTO app_error t
USING (SELECT 'E016' AS error_code, 'TABLE_NOT_ALLOWED' AS error_name, 'USER' AS severity,
              'You cannot add information to that table.' AS user_message,
              'Pick one of the tables in the list.' AS hint FROM dual
       UNION ALL
       SELECT 'E017', 'COLUMN_NOT_ALLOWED', 'USER',
              'That field cannot be changed or added here.',
              'Use only the fields shown on the form.' FROM dual
       UNION ALL
       SELECT 'E018', 'VALUE_INVALID', 'USER',
              'That value is not valid for this field.',
              'Check the type, range and allowed values shown on the form.' FROM dual
       UNION ALL
       SELECT 'E019', 'TOO_MANY_SUBMISSIONS', 'USER',
              'You have sent many contributions in a short time.',
              'Please wait a while and try again.' FROM dual
       UNION ALL
       SELECT 'E020', 'CONTRIBUTION_NOT_FOUND', 'USER',
              'I could not find that contribution.',
              'Check the number and try again.' FROM dual
       UNION ALL
       SELECT 'E021', 'ALREADY_REVIEWED', 'USER',
              'That contribution has already been reviewed.',
              'No further action is needed.' FROM dual
       UNION ALL
       SELECT 'E022', 'ROW_NOT_FOUND', 'USER',
              'I could not find that record.',
              'Check the key and try again.' FROM dual
       UNION ALL
       SELECT 'E023', 'OUT_OF_SCOPE', 'USER',
              'That change is outside what an administrator may edit.',
              'Only the listed tables and fields can be edited.' FROM dual
       UNION ALL
       SELECT 'E024', 'VERIFIED_PROTECTED', 'USER',
              'That record is verified and cannot be changed directly.',
              'Send a contribution instead and an administrator will review it.' FROM dual
       UNION ALL
       SELECT 'E025', 'DUPLICATE_CONTRIBUTION', 'USER',
              'The same contribution is already waiting for review.',
              'No need to send it again.' FROM dual
       UNION ALL
       SELECT 'E026', 'HISTORY_LOCKED', 'SYSTEM',
              'The history cannot be changed.',
              'History records are permanent.' FROM dual
       UNION ALL
       SELECT 'E027', 'ADMIN_EDIT_LIMIT', 'USER',
              'The limit of administrator edits for this hour has been reached.',
              'Please try again later.' FROM dual) s
ON (t.error_code = s.error_code)
WHEN MATCHED THEN UPDATE SET t.error_name = s.error_name, t.severity = s.severity,
                             t.user_message = s.user_message, t.hint = s.hint
WHEN NOT MATCHED THEN INSERT (error_code, error_name, severity, user_message, hint)
VALUES (s.error_code, s.error_name, s.severity, s.user_message, s.hint);
MERGE INTO app_notice t
USING (SELECT 'N008' AS notice_code, 'GUEST_DATA' AS notice_name,
              'Some information used here was added by a visitor and is not verified yet.' AS message,
              'ALL' AS applies_to FROM dual) s
ON (t.notice_code = s.notice_code)
WHEN MATCHED THEN UPDATE SET t.notice_name = s.notice_name, t.message = s.message, t.applies_to = s.applies_to
WHEN NOT MATCHED THEN INSERT (notice_code, notice_name, message, applies_to)
VALUES (s.notice_code, s.notice_name, s.message, s.applies_to);
COMMIT;
SELECT error_code, error_name, severity FROM app_error WHERE error_code BETWEEN 'E016' AND 'E027' ORDER BY error_code;
SELECT setting_name, setting_value FROM app_setting ORDER BY setting_name;
-- ===================================================================================
-- PART 41_pkg_trg_util.sql
-- ===================================================================================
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
-- ===================================================================================
-- PART 42_triggers_contribution.sql
-- ===================================================================================
CREATE OR REPLACE TRIGGER trg_contribution_validate
BEFORE INSERT ON contribution
FOR EACH ROW
DECLARE
  v_tab   contributable_table.table_name%TYPE;
  v_allow contributable_table.allow_new_row%TYPE;
  v_col   contributable_column.column_name%TYPE;
BEGIN
  BEGIN
    SELECT table_name, allow_new_row INTO v_tab, v_allow
      FROM contributable_table WHERE UPPER(table_name) = UPPER(:NEW.table_name);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E016');
  END;
  :NEW.table_name := v_tab;
  IF :NEW.kind IS NULL OR :NEW.kind NOT IN ('CORRECTION', 'MISSING', 'NEW_ROW') THEN
    pkg_errors.raise_app('E018');
  END IF;
  IF :NEW.kind IN ('CORRECTION', 'MISSING') THEN
    BEGIN
      SELECT column_name INTO v_col FROM contributable_column
       WHERE UPPER(table_name) = UPPER(v_tab) AND UPPER(column_name) = UPPER(:NEW.column_name);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E017');
    END;
    :NEW.column_name := v_col;
    pkg_trg_util.validate_value(v_tab, v_col, :NEW.new_value);
    pkg_trg_util.check_target_row(v_tab, :NEW.row_key);
  ELSE
    IF v_allow <> 'Y' THEN pkg_errors.raise_app('E016'); END IF;
    pkg_trg_util.validate_new_row(v_tab, :NEW.payload_json);
  END IF;
  IF :NEW.note IS NOT NULL THEN
    pkg_trg_util.check_free_text(:NEW.note);
  END IF;
END trg_contribution_validate;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_contribution_autofill
BEFORE INSERT ON contribution
FOR EACH ROW
FOLLOWS trg_contribution_validate
DECLARE
  v_aff contributable_table.new_row_affects_verdict%TYPE;
BEGIN
  IF :NEW.submitted_by IS NULL THEN
    :NEW.submitted_by := pkg_trg_util.actor;
  END IF;
  :NEW.submitted_at := SYSTIMESTAMP;
  :NEW.status := 'PENDING';
  IF :NEW.kind = 'NEW_ROW' AND NVL(:NEW.applied, 'N') = 'Y' THEN
    SELECT new_row_affects_verdict INTO v_aff
      FROM contributable_table WHERE table_name = :NEW.table_name;
    IF v_aff = 'N' THEN
      :NEW.applied := 'Y';
    ELSE
      :NEW.applied := 'N';
    END IF;
  ELSE
    :NEW.applied := 'N';
  END IF;
  IF :NEW.applied = 'N' THEN
    :NEW.applied_at := NULL;
    :NEW.applied_row_key := NULL;
  END IF;
  IF :NEW.kind IN ('CORRECTION', 'MISSING') THEN
    :NEW.old_value := pkg_trg_util.current_value(:NEW.table_name, :NEW.row_key, :NEW.column_name);
  END IF;
END trg_contribution_autofill;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_contribution_limits
FOR INSERT ON contribution
FOLLOWS trg_contribution_autofill
COMPOUND TRIGGER
  TYPE t_rec IS RECORD (
    submitted_by VARCHAR2(100),
    table_name   VARCHAR2(30),
    row_key      VARCHAR2(200),
    column_name  VARCHAR2(30),
    new_value    VARCHAR2(1000),
    payload_txt  VARCHAR2(4000));
  TYPE t_recs IS TABLE OF t_rec INDEX BY PLS_INTEGER;
  g_recs t_recs;

  BEFORE EACH ROW IS
    i PLS_INTEGER;
  BEGIN
    i := g_recs.COUNT + 1;
    g_recs(i).submitted_by := :NEW.submitted_by;
    g_recs(i).table_name := :NEW.table_name;
    g_recs(i).row_key := :NEW.row_key;
    g_recs(i).column_name := :NEW.column_name;
    g_recs(i).new_value := :NEW.new_value;
    g_recs(i).payload_txt := DBMS_LOB.SUBSTR(:NEW.payload_json, 4000, 1);
  END BEFORE EACH ROW;

  AFTER STATEMENT IS
    v_cnt   NUMBER;
    v_limit NUMBER;
    v_by    VARCHAR2(100);
    v_tab   VARCHAR2(30);
    v_key   VARCHAR2(200);
    v_col   VARCHAR2(30);
    v_val   VARCHAR2(1000);
    v_pay   VARCHAR2(4000);
  BEGIN
    FOR i IN 1 .. g_recs.COUNT LOOP
      v_by := g_recs(i).submitted_by;
      v_tab := g_recs(i).table_name;
      v_key := g_recs(i).row_key;
      v_col := g_recs(i).column_name;
      v_val := g_recs(i).new_value;
      v_pay := g_recs(i).payload_txt;
      SELECT COUNT(*) INTO v_cnt
        FROM contribution c
       WHERE c.status = 'PENDING'
         AND c.submitted_by = v_by
         AND c.table_name = v_tab
         AND NVL(c.row_key, '~') = NVL(v_key, '~')
         AND NVL(c.column_name, '~') = NVL(v_col, '~')
         AND NVL(c.new_value, '~') = NVL(v_val, '~')
         AND NVL(DBMS_LOB.SUBSTR(c.payload_json, 4000, 1), '~') = NVL(v_pay, '~');
      IF v_cnt > 1 THEN pkg_errors.raise_app('E025'); END IF;
      IF pkg_trg_util.actor_role = 'GUEST' THEN
        v_limit := NVL(pkg_trg_util.setting('guest_submissions_per_hour'), 10);
        SELECT COUNT(*) INTO v_cnt
          FROM contribution c
         WHERE c.submitted_by = v_by
           AND c.submitted_at > SYSTIMESTAMP - INTERVAL '1' HOUR;
        IF v_cnt > v_limit THEN pkg_errors.raise_app('E019'); END IF;
      END IF;
    END LOOP;
    g_recs.DELETE;
  END AFTER STATEMENT;
END trg_contribution_limits;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_contribution_review
BEFORE UPDATE ON contribution
FOR EACH ROW
DECLARE
  FUNCTION diff(a IN VARCHAR2, b IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    IF a IS NULL AND b IS NULL THEN RETURN FALSE; END IF;
    IF a IS NULL OR b IS NULL THEN RETURN TRUE; END IF;
    RETURN a <> b;
  END diff;
  FUNCTION diff_ts(a IN TIMESTAMP, b IN TIMESTAMP) RETURN BOOLEAN IS
  BEGIN
    IF a IS NULL AND b IS NULL THEN RETURN FALSE; END IF;
    IF a IS NULL OR b IS NULL THEN RETURN TRUE; END IF;
    RETURN a <> b;
  END diff_ts;
  FUNCTION diff_clob(a IN CLOB, b IN CLOB) RETURN BOOLEAN IS
  BEGIN
    IF a IS NULL AND b IS NULL THEN RETURN FALSE; END IF;
    IF a IS NULL OR b IS NULL THEN RETURN TRUE; END IF;
    RETURN DBMS_LOB.COMPARE(a, b) <> 0;
  END diff_clob;
BEGIN
  IF :OLD.status <> 'PENDING' THEN
    pkg_errors.raise_app('E021');
  END IF;
  IF :NEW.status <> :OLD.status THEN
    IF :NEW.status NOT IN ('APPROVED', 'REJECTED') THEN
      pkg_errors.raise_app('E018');
    END IF;
    IF NOT pkg_trg_util.is_system THEN
      pkg_session.require_admin;
    END IF;
    IF pkg_trg_util.is_system THEN
      :NEW.reviewed_by := pkg_trg_util.actor;
    ELSE
      :NEW.reviewed_by := SYS_CONTEXT('ADVISOR_CTX', 'USER_NAME');
    END IF;
    :NEW.reviewed_at := SYSTIMESTAMP;
  ELSE
    IF diff(:OLD.review_note, :NEW.review_note) OR diff(:OLD.reviewed_by, :NEW.reviewed_by)
       OR diff_ts(:OLD.reviewed_at, :NEW.reviewed_at) THEN
      pkg_errors.raise_app('E018');
    END IF;
  END IF;
  IF :OLD.contribution_id <> :NEW.contribution_id
     OR diff_ts(:OLD.submitted_at, :NEW.submitted_at)
     OR diff(:OLD.submitted_by, :NEW.submitted_by)
     OR diff(:OLD.kind, :NEW.kind)
     OR diff(:OLD.table_name, :NEW.table_name)
     OR diff(:OLD.row_key, :NEW.row_key)
     OR diff(:OLD.column_name, :NEW.column_name)
     OR diff(:OLD.old_value, :NEW.old_value)
     OR diff(:OLD.new_value, :NEW.new_value)
     OR diff_clob(:OLD.payload_json, :NEW.payload_json)
     OR diff(:OLD.note, :NEW.note) THEN
    pkg_errors.raise_app('E018');
  END IF;
END trg_contribution_review;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_contribution_history
AFTER INSERT OR UPDATE ON contribution
FOR EACH ROW
DECLARE
  v_new VARCHAR2(1000);
BEGIN
  IF INSERTING THEN
    IF :NEW.kind = 'NEW_ROW' THEN
      v_new := 'NEW ROW: ' || DBMS_LOB.SUBSTR(:NEW.payload_json, 900, 1);
    ELSE
      v_new := :NEW.new_value;
    END IF;
    pkg_trg_util.write_history('SUBMIT', :NEW.table_name, :NEW.row_key, :NEW.column_name,
                               :NEW.old_value, v_new, :NEW.contribution_id, :NEW.note);
  ELSIF UPDATING AND :NEW.status <> :OLD.status THEN
    pkg_trg_util.write_history(CASE WHEN :NEW.status = 'APPROVED' THEN 'APPROVE' ELSE 'REJECT' END,
                               :NEW.table_name, :NEW.row_key, :NEW.column_name,
                               :OLD.status, :NEW.status, :NEW.contribution_id, :NEW.review_note);
  END IF;
END trg_contribution_history;
/
SHOW ERRORS
-- ===================================================================================
-- PART 43_triggers_audit.sql
-- ===================================================================================
CREATE OR REPLACE TRIGGER trg_audit_sector_alias
AFTER INSERT OR UPDATE OR DELETE ON sector_alias
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('sector_alias', 'alias_id=' || pkg_trg_util.num_text(:NEW.alias_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('sector_alias', 'alias_id=' || pkg_trg_util.num_text(:OLD.alias_id));
  ELSE
    v_key := 'alias_id=' || pkg_trg_util.num_text(:OLD.alias_id);
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_id',
      pkg_trg_util.num_text(:OLD.alias_id), pkg_trg_util.num_text(:NEW.alias_id));
    pkg_trg_util.audit_update('sector_alias', v_key, 'sector_id',
      pkg_trg_util.num_text(:OLD.sector_id), pkg_trg_util.num_text(:NEW.sector_id));
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_text', :OLD.alias_text, :NEW.alias_text);
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_key', :OLD.alias_key, :NEW.alias_key);
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_kind', :OLD.alias_kind, :NEW.alias_kind);
    pkg_trg_util.audit_update('sector_alias', v_key, 'confidence', :OLD.confidence, :NEW.confidence);
    pkg_trg_util.audit_update('sector_alias', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_sector_alias;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_activity
AFTER INSERT OR UPDATE OR DELETE ON activity
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('activity', 'activity_id=' || :NEW.activity_id);
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('activity', 'activity_id=' || :OLD.activity_id);
  ELSE
    v_key := 'activity_id=' || :OLD.activity_id;
    pkg_trg_util.audit_update('activity', v_key, 'activity_id', :OLD.activity_id, :NEW.activity_id);
    pkg_trg_util.audit_update('activity', v_key, 'activity_name', :OLD.activity_name, :NEW.activity_name);
    pkg_trg_util.audit_update('activity', v_key, 'category_code', :OLD.category_code, :NEW.category_code);
    pkg_trg_util.audit_update('activity', v_key, 'subcategory_id',
      pkg_trg_util.num_text(:OLD.subcategory_id), pkg_trg_util.num_text(:NEW.subcategory_id));
    pkg_trg_util.audit_update('activity', v_key, 'scale_code', :OLD.scale_code, :NEW.scale_code);
    pkg_trg_util.audit_update('activity', v_key, 'min_kw',
      pkg_trg_util.num_text(:OLD.min_kw), pkg_trg_util.num_text(:NEW.min_kw));
    pkg_trg_util.audit_update('activity', v_key, 'typical_kw',
      pkg_trg_util.num_text(:OLD.typical_kw), pkg_trg_util.num_text(:NEW.typical_kw));
    pkg_trg_util.audit_update('activity', v_key, 'peak_kw',
      pkg_trg_util.num_text(:OLD.peak_kw), pkg_trg_util.num_text(:NEW.peak_kw));
    pkg_trg_util.audit_update('activity', v_key, 'phase', :OLD.phase, :NEW.phase);
    pkg_trg_util.audit_update('activity', v_key, 'hours_per_day',
      pkg_trg_util.num_text(:OLD.hours_per_day), pkg_trg_util.num_text(:NEW.hours_per_day));
    pkg_trg_util.audit_update('activity', v_key, 'load_profile', :OLD.load_profile, :NEW.load_profile);
    pkg_trg_util.audit_update('activity', v_key, 'zoning_group_code', :OLD.zoning_group_code, :NEW.zoning_group_code);
    pkg_trg_util.audit_update('activity', v_key, 'notes', :OLD.notes, :NEW.notes);
    pkg_trg_util.audit_update('activity', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_activity;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_sector_zone
AFTER INSERT OR UPDATE OR DELETE ON sector_zone
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('sector_zone',
      'sector_id=' || pkg_trg_util.num_text(:NEW.sector_id) || ';zone_code=' || :NEW.zone_code);
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('sector_zone',
      'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id) || ';zone_code=' || :OLD.zone_code);
  ELSE
    v_key := 'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id) || ';zone_code=' || :OLD.zone_code;
    pkg_trg_util.audit_update('sector_zone', v_key, 'sector_id',
      pkg_trg_util.num_text(:OLD.sector_id), pkg_trg_util.num_text(:NEW.sector_id));
    pkg_trg_util.audit_update('sector_zone', v_key, 'zone_code', :OLD.zone_code, :NEW.zone_code);
    pkg_trg_util.audit_update('sector_zone', v_key, 'is_dominant', :OLD.is_dominant, :NEW.is_dominant);
  END IF;
END trg_audit_sector_zone;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_sector_zoning
AFTER INSERT OR UPDATE OR DELETE ON sector_zoning
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('sector_zoning', 'sector_id=' || pkg_trg_util.num_text(:NEW.sector_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('sector_zoning', 'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id));
  ELSE
    v_key := 'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'sector_id',
      pkg_trg_util.num_text(:OLD.sector_id), pkg_trg_util.num_text(:NEW.sector_id));
    pkg_trg_util.audit_update('sector_zoning', v_key, 'dominant_zone_code',
      :OLD.dominant_zone_code, :NEW.dominant_zone_code);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'basis', :OLD.basis, :NEW.basis);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'confidence', :OLD.confidence, :NEW.confidence);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_sector_zoning;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_zone_rule
AFTER INSERT OR UPDATE OR DELETE ON zone_rule
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('zone_rule', 'rule_id=' || pkg_trg_util.num_text(:NEW.rule_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('zone_rule', 'rule_id=' || pkg_trg_util.num_text(:OLD.rule_id));
  ELSE
    v_key := 'rule_id=' || pkg_trg_util.num_text(:OLD.rule_id);
    pkg_trg_util.audit_update('zone_rule', v_key, 'rule_id',
      pkg_trg_util.num_text(:OLD.rule_id), pkg_trg_util.num_text(:NEW.rule_id));
    pkg_trg_util.audit_update('zone_rule', v_key, 'zone_code', :OLD.zone_code, :NEW.zone_code);
    pkg_trg_util.audit_update('zone_rule', v_key, 'zoning_group_code', :OLD.zoning_group_code, :NEW.zoning_group_code);
    pkg_trg_util.audit_update('zone_rule', v_key, 'rule_status', :OLD.rule_status, :NEW.rule_status);
    pkg_trg_util.audit_update('zone_rule', v_key, 'condition_text', :OLD.condition_text, :NEW.condition_text);
    pkg_trg_util.audit_update('zone_rule', v_key, 'evidence_level', :OLD.evidence_level, :NEW.evidence_level);
    pkg_trg_util.audit_update('zone_rule', v_key, 'source_note', :OLD.source_note, :NEW.source_note);
  END IF;
END trg_audit_zone_rule;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_station
AFTER INSERT OR UPDATE OR DELETE ON station
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('station', 'station_id=' || pkg_trg_util.num_text(:NEW.station_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('station', 'station_id=' || pkg_trg_util.num_text(:OLD.station_id));
  ELSE
    v_key := 'station_id=' || pkg_trg_util.num_text(:OLD.station_id);
    pkg_trg_util.audit_update('station', v_key, 'station_id',
      pkg_trg_util.num_text(:OLD.station_id), pkg_trg_util.num_text(:NEW.station_id));
    pkg_trg_util.audit_update('station', v_key, 'station_name', :OLD.station_name, :NEW.station_name);
    pkg_trg_util.audit_update('station', v_key, 'station_type', :OLD.station_type, :NEW.station_type);
    pkg_trg_util.audit_update('station', v_key, 'country', :OLD.country, :NEW.country);
    pkg_trg_util.audit_update('station', v_key, 'station_status', :OLD.station_status, :NEW.station_status);
    pkg_trg_util.audit_update('station', v_key, 'lon',
      pkg_trg_util.num_text(:OLD.lon), pkg_trg_util.num_text(:NEW.lon));
    pkg_trg_util.audit_update('station', v_key, 'lat',
      pkg_trg_util.num_text(:OLD.lat), pkg_trg_util.num_text(:NEW.lat));
    pkg_trg_util.audit_update('station', v_key, 'highest_kv_existing',
      pkg_trg_util.num_text(:OLD.highest_kv_existing), pkg_trg_util.num_text(:NEW.highest_kv_existing));
    pkg_trg_util.audit_update('station', v_key, 'position_confidence',
      :OLD.position_confidence, :NEW.position_confidence);
    pkg_trg_util.audit_update('station', v_key, 'position_note', :OLD.position_note, :NEW.position_note);
    pkg_trg_util.audit_update('station', v_key, 'current_place_name',
      :OLD.current_place_name, :NEW.current_place_name);
    pkg_trg_util.audit_update('station', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_station;
/
SHOW ERRORS
-- ===================================================================================
-- PART 44_triggers_data.sql
-- ===================================================================================
CREATE OR REPLACE TRIGGER trg_sector_alias_before
BEFORE INSERT OR UPDATE OF alias_text ON sector_alias
FOR EACH ROW
BEGIN
  :NEW.alias_key := pkg_resolve.norm_key(:NEW.alias_text);
  IF INSERTING THEN
    IF :NEW.alias_id IS NULL THEN
      :NEW.alias_id := seq_sector_alias_id.NEXTVAL;
    END IF;
    IF :NEW.confidence IS NULL THEN
      :NEW.confidence := 'LOW';
    END IF;
  END IF;
END trg_sector_alias_before;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_activity_before
BEFORE INSERT ON activity
FOR EACH ROW
DECLARE
  v_seq NUMBER;
  v_sub NUMBER;
BEGIN
  IF :NEW.activity_id IS NULL THEN
    SELECT seq_activity_guest.NEXTVAL INTO v_seq FROM dual;
    :NEW.activity_id := 'A' || TO_CHAR(v_seq);
  END IF;
  IF :NEW.subcategory_id IS NULL THEN
    SELECT MIN(subcategory_id) INTO v_sub FROM activity_subcategory
     WHERE category_code = :NEW.category_code;
    :NEW.subcategory_id := v_sub;
  END IF;
  IF :NEW.phase IS NULL THEN :NEW.phase := 'single'; END IF;
  IF :NEW.hours_per_day IS NULL THEN :NEW.hours_per_day := 8; END IF;
  IF :NEW.load_profile IS NULL THEN :NEW.load_profile := 'Daytime'; END IF;
END trg_activity_before;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_source_tag_sector_alias
BEFORE INSERT OR UPDATE ON sector_alias
FOR EACH ROW
DECLARE
  v_role VARCHAR2(10);
BEGIN
  v_role := pkg_trg_util.actor_role;
  IF INSERTING THEN
    IF v_role = 'GUEST' THEN
      :NEW.source_tag := 'GUEST_UNVERIFIED';
    ELSIF v_role = 'ADMIN' AND :NEW.source_tag IS NULL THEN
      :NEW.source_tag := 'ADMIN_ADDED';
    END IF;
  ELSIF v_role = 'GUEST' THEN
    :NEW.source_tag := :OLD.source_tag;
  END IF;
END trg_source_tag_sector_alias;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_source_tag_activity
BEFORE INSERT OR UPDATE ON activity
FOR EACH ROW
DECLARE
  v_role VARCHAR2(10);
BEGIN
  v_role := pkg_trg_util.actor_role;
  IF INSERTING THEN
    IF v_role = 'GUEST' THEN
      :NEW.source_tag := 'GUEST_UNVERIFIED';
    ELSIF v_role = 'ADMIN' AND :NEW.source_tag IS NULL THEN
      :NEW.source_tag := 'ADMIN_ADDED';
    END IF;
  ELSIF v_role = 'GUEST' THEN
    :NEW.source_tag := :OLD.source_tag;
  END IF;
END trg_source_tag_activity;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_source_tag_station
BEFORE INSERT OR UPDATE ON station
FOR EACH ROW
DECLARE
  v_role VARCHAR2(10);
BEGIN
  v_role := pkg_trg_util.actor_role;
  IF INSERTING THEN
    IF v_role = 'GUEST' THEN
      :NEW.source_tag := 'GUEST_UNVERIFIED';
    ELSIF v_role = 'ADMIN' AND :NEW.source_tag IS NULL THEN
      :NEW.source_tag := 'ADMIN_ADDED';
    END IF;
  ELSIF v_role = 'GUEST' THEN
    :NEW.source_tag := :OLD.source_tag;
  END IF;
END trg_source_tag_station;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_sector_alias
BEFORE UPDATE OR DELETE ON sector_alias
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_sector_alias;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_activity
BEFORE UPDATE OR DELETE ON activity
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_activity;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_sector_zone
BEFORE UPDATE OR DELETE ON sector_zone
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    pkg_errors.raise_app('E024');
  END IF;
END trg_protect_sector_zone;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_sector_zoning
BEFORE UPDATE OR DELETE ON sector_zoning
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_sector_zoning;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_zone_rule
BEFORE UPDATE OR DELETE ON zone_rule
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    pkg_errors.raise_app('E024');
  END IF;
END trg_protect_zone_rule;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_station
BEFORE UPDATE OR DELETE ON station
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_station;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_history_locked
BEFORE UPDATE OR DELETE ON change_history
BEGIN
  pkg_errors.raise_app('E026');
END trg_history_locked;
/
SHOW ERRORS