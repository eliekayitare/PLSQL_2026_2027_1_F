SET DEFINE OFF
-- 42_triggers_contribution.sql : triggers T01 to T05 on table contribution
-- Order of the BEFORE INSERT triggers: T01 validate, then T02 autofill, then T03 limits (FOLLOWS chain).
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
-- T03 is a compound trigger: it reads the table contribution only AFTER STATEMENT (no mutating table error).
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
      -- the new row itself is already counted, so more than one identical row means a duplicate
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