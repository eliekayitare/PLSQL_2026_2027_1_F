-- =====================================================================
-- ARMS - audit history with four automatic triggers
-- ---------------------------------------------------------------------
-- Every insert, update and delete on GRADES, STUDENTS, ENROLLMENTS and
-- APP_USERS is written to AUDIT_LOG by a trigger, with:
--   * the app user who did it (the user who passed pkg_security.check_access),
--     or '(direct SQL)' when the change was made without logging in,
--   * the database user, the OS user and the program used,
--   * only the columns that changed (old value -> new value).
--
-- The audit row is part of the same transaction as the change:
-- if the change is rolled back, so is its audit row.
-- AUDIT_LOG itself cannot be updated or deleted (ORA-20501).
--
-- The bulk load of the dataset (pkg_load) writes one summary row
-- instead of one row per loaded record.
--
-- Run after 05_business_rules.sql and before 07_dataset_tables.sql.
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. Table
-- ---------------------------------------------------------------------
CREATE TABLE Audit_Log (
    audit_id      NUMBER GENERATED ALWAYS AS IDENTITY
                  CONSTRAINT pk_audit_log PRIMARY KEY,
    changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    table_name    VARCHAR2(30)  NOT NULL,
    action        VARCHAR2(12)  NOT NULL
                  CONSTRAINT ck_audit_action
                  CHECK (action IN ('INSERT', 'UPDATE', 'DELETE', 'BULK_LOAD', 'BULK_DELETE')),
    record_key    VARCHAR2(200),
    old_values    VARCHAR2(4000),
    new_values    VARCHAR2(4000),
    -- No foreign key: the history must survive even if a user is removed
    app_user_id   INT,
    app_username  VARCHAR2(50)  NOT NULL,
    db_user       VARCHAR2(128) NOT NULL,
    os_user       VARCHAR2(128),
    program       VARCHAR2(100)
);

CREATE INDEX ix_audit_table_time ON Audit_Log (table_name, changed_at);
CREATE INDEX ix_audit_app_user   ON Audit_Log (app_username, changed_at);

-- Who may read the audit history
INSERT INTO Role_Permissions VALUES ('ADMIN',     'VIEW_AUDIT');
INSERT INTO Role_Permissions VALUES ('REGISTRAR', 'VIEW_AUDIT');
COMMIT;

-- ---------------------------------------------------------------------
-- 2. pkg_audit
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_audit AS
    -- FALSE while a bulk load runs, so the triggers do not write
    -- one audit row per loaded record
    FUNCTION is_on RETURN BOOLEAN;

    -- Used by the triggers: adds "column=value" to the old and new
    -- lists when the value changed
    PROCEDURE diff (p_old    IN OUT VARCHAR2,
                    p_new    IN OUT VARCHAR2,
                    p_column IN VARCHAR2,
                    p_before IN VARCHAR2,
                    p_after  IN VARCHAR2);

    -- Used by the triggers: writes one row to AUDIT_LOG
    PROCEDURE log (p_table  IN VARCHAR2,
                   p_action IN VARCHAR2,
                   p_key    IN VARCHAR2,
                   p_old    IN VARCHAR2,
                   p_new    IN VARCHAR2);

    -- Bulk load: needs RUN_LOAD. end_bulk writes one summary row.
    PROCEDURE start_bulk  (p_user_id IN NUMBER);
    PROCEDURE end_bulk    (p_action  IN VARCHAR2, p_summary IN VARCHAR2);
    PROCEDURE cancel_bulk;

    -- Latest changes, newest first (needs VIEW_AUDIT: ADMIN or REGISTRAR)
    PROCEDURE show_history (p_user_id IN NUMBER,
                            p_table   IN VARCHAR2 DEFAULT NULL,
                            p_rows    IN NUMBER   DEFAULT 15);
END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS

    g_bulk BOOLEAN := FALSE;

    FUNCTION is_on RETURN BOOLEAN IS
    BEGIN
        RETURN NOT g_bulk;
    END is_on;

    PROCEDURE diff (p_old    IN OUT VARCHAR2,
                    p_new    IN OUT VARCHAR2,
                    p_column IN VARCHAR2,
                    p_before IN VARCHAR2,
                    p_after  IN VARCHAR2) IS
    BEGIN
        IF (p_before IS NULL AND p_after IS NULL) OR p_before = p_after THEN
            RETURN;
        END IF;
        p_old := SUBSTR(p_old || CASE WHEN p_old IS NOT NULL THEN '; ' END
                        || p_column || '=' || NVL(p_before, '(empty)'), 1, 4000);
        p_new := SUBSTR(p_new || CASE WHEN p_new IS NOT NULL THEN '; ' END
                        || p_column || '=' || NVL(p_after, '(empty)'), 1, 4000);
    END diff;

    PROCEDURE log (p_table  IN VARCHAR2,
                   p_action IN VARCHAR2,
                   p_key    IN VARCHAR2,
                   p_old    IN VARCHAR2,
                   p_new    IN VARCHAR2) IS
    BEGIN
        -- An UPDATE that changed nothing is not worth a row
        IF p_action = 'UPDATE' AND p_old IS NULL AND p_new IS NULL THEN
            RETURN;
        END IF;

        INSERT INTO Audit_Log (table_name, action, record_key, old_values, new_values,
                               app_user_id, app_username, db_user, os_user, program)
        VALUES (p_table,
                p_action,
                SUBSTR(p_key, 1, 200),
                CASE WHEN p_action <> 'INSERT' THEN p_old END,
                CASE WHEN p_action <> 'DELETE' THEN p_new END,
                pkg_security.current_user_id,
                -- The app user is kept in pkg_security when the access check
                -- passes, so no query on APP_USERS is needed here (a trigger on
                -- APP_USERS may not read APP_USERS: ORA-04091)
                COALESCE(pkg_security.current_username,
                         SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'),
                         '(direct SQL)'),
                SYS_CONTEXT('USERENV', 'SESSION_USER'),
                SUBSTR(SYS_CONTEXT('USERENV', 'OS_USER'), 1, 128),
                SUBSTR(SYS_CONTEXT('USERENV', 'MODULE'), 1, 100));
    END log;

    PROCEDURE start_bulk (p_user_id IN NUMBER) IS
    BEGIN
        -- Only someone allowed to load data may pause the row-by-row audit
        pkg_security.check_access(p_user_id, 'RUN_LOAD');
        g_bulk := TRUE;
    END start_bulk;

    PROCEDURE end_bulk (p_action IN VARCHAR2, p_summary IN VARCHAR2) IS
    BEGIN
        g_bulk := FALSE;
        log('DATASET', p_action, 'OULAD dataset', NULL, p_summary);
    END end_bulk;

    PROCEDURE cancel_bulk IS
    BEGIN
        g_bulk := FALSE;
    END cancel_bulk;

    PROCEDURE show_history (p_user_id IN NUMBER,
                            p_table   IN VARCHAR2 DEFAULT NULL,
                            p_rows    IN NUMBER   DEFAULT 15) IS
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_AUDIT');
        DBMS_OUTPUT.PUT_LINE('AUDIT HISTORY' || CASE WHEN p_table IS NOT NULL
                             THEN ' - ' || UPPER(p_table) END || ' (newest first)');
        FOR r IN (SELECT *
                  FROM  (SELECT audit_id, TO_CHAR(changed_at, 'DD-Mon HH24:MI:SS') AS at_time,
                                table_name, action, record_key, old_values, new_values,
                                app_username, db_user, program
                         FROM   Audit_Log
                         WHERE  p_table IS NULL OR table_name = UPPER(p_table)
                         ORDER  BY audit_id DESC)
                  WHERE ROWNUM <= p_rows)
        LOOP
            DBMS_OUTPUT.PUT_LINE('#' || r.audit_id || '  ' || r.at_time || '  ' || r.action
                || ' ' || r.table_name || '  ' || r.record_key);
            DBMS_OUTPUT.PUT_LINE('      by ' || r.app_username || '  (db user ' || r.db_user
                || ', ' || NVL(r.program, 'unknown program') || ')');
            IF r.old_values IS NOT NULL THEN
                DBMS_OUTPUT.PUT_LINE('      before: ' || r.old_values);
            END IF;
            IF r.new_values IS NOT NULL THEN
                DBMS_OUTPUT.PUT_LINE('      after : ' || r.new_values);
            END IF;
        END LOOP;
    END show_history;

END pkg_audit;
/

-- ---------------------------------------------------------------------
-- 3. The four audit triggers
-- ---------------------------------------------------------------------

-- Trigger 1: every grade entered, changed or removed
CREATE OR REPLACE TRIGGER trg_audit_grades
AFTER INSERT OR UPDATE OR DELETE ON Grades
FOR EACH ROW
DECLARE
    v_old VARCHAR2(4000);
    v_new VARCHAR2(4000);
BEGIN
    IF pkg_audit.is_on THEN
        pkg_audit.diff(v_old, v_new, 'student_id', :OLD.student_id,  :NEW.student_id);
        pkg_audit.diff(v_old, v_new, 'course_id',  :OLD.course_id,   :NEW.course_id);
        pkg_audit.diff(v_old, v_new, 'term',       :OLD.term,        :NEW.term);
        pkg_audit.diff(v_old, v_new, 'grade',      TRIM(:OLD.grade), TRIM(:NEW.grade));
        pkg_audit.diff(v_old, v_new, 'comments',   :OLD.comments,    :NEW.comments);
        pkg_audit.log('GRADES',
                      CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                      'grade ' || NVL(:NEW.grade_id, :OLD.grade_id)
                      || ' (student ' || NVL(:NEW.student_id, :OLD.student_id)
                      || ', course '  || NVL(:NEW.course_id,  :OLD.course_id)
                      || ', '         || NVL(:NEW.term,       :OLD.term) || ')',
                      v_old, v_new);
    END IF;
END;
/

-- Trigger 2: student details and status
CREATE OR REPLACE TRIGGER trg_audit_students
AFTER INSERT OR UPDATE OR DELETE ON Students
FOR EACH ROW
DECLARE
    v_old VARCHAR2(4000);
    v_new VARCHAR2(4000);
BEGIN
    IF pkg_audit.is_on THEN
        pkg_audit.diff(v_old, v_new, 'name',              :OLD.name,              :NEW.name);
        pkg_audit.diff(v_old, v_new, 'contact_info',      :OLD.contact_info,      :NEW.contact_info);
        pkg_audit.diff(v_old, v_new, 'enrollment_status', :OLD.enrollment_status, :NEW.enrollment_status);
        pkg_audit.diff(v_old, v_new, 'enrollment_date',
                       TO_CHAR(:OLD.enrollment_date, 'YYYY-MM-DD'),
                       TO_CHAR(:NEW.enrollment_date, 'YYYY-MM-DD'));
        pkg_audit.log('STUDENTS',
                      CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                      'student ' || NVL(:NEW.student_id, :OLD.student_id)
                      || ' ' || NVL(:NEW.name, :OLD.name),
                      v_old, v_new);
    END IF;
END;
/

-- Trigger 3: enrollments added, moved or removed
CREATE OR REPLACE TRIGGER trg_audit_enrollments
AFTER INSERT OR UPDATE OR DELETE ON Enrollments
FOR EACH ROW
DECLARE
    v_old VARCHAR2(4000);
    v_new VARCHAR2(4000);
BEGIN
    IF pkg_audit.is_on THEN
        pkg_audit.diff(v_old, v_new, 'student_id', :OLD.student_id, :NEW.student_id);
        pkg_audit.diff(v_old, v_new, 'course_id',  :OLD.course_id,  :NEW.course_id);
        pkg_audit.diff(v_old, v_new, 'term',       :OLD.term,       :NEW.term);
        pkg_audit.diff(v_old, v_new, 'enrollment_date',
                       TO_CHAR(:OLD.enrollment_date, 'YYYY-MM-DD'),
                       TO_CHAR(:NEW.enrollment_date, 'YYYY-MM-DD'));
        pkg_audit.log('ENROLLMENTS',
                      CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                      'enrollment ' || NVL(:NEW.enrollment_id, :OLD.enrollment_id)
                      || ' (student ' || NVL(:NEW.student_id, :OLD.student_id)
                      || ', course '  || NVL(:NEW.course_id,  :OLD.course_id)
                      || ', '         || NVL(:NEW.term,       :OLD.term) || ')',
                      v_old, v_new);
    END IF;
END;
/

-- Trigger 4: logins, roles and account status (who can do what)
CREATE OR REPLACE TRIGGER trg_audit_app_users
AFTER INSERT OR UPDATE OR DELETE ON App_Users
FOR EACH ROW
DECLARE
    v_old VARCHAR2(4000);
    v_new VARCHAR2(4000);
BEGIN
    IF pkg_audit.is_on THEN
        pkg_audit.diff(v_old, v_new, 'username',      :OLD.username,      :NEW.username);
        pkg_audit.diff(v_old, v_new, 'full_name',     :OLD.full_name,     :NEW.full_name);
        pkg_audit.diff(v_old, v_new, 'role',          :OLD.role_code,     :NEW.role_code);
        pkg_audit.diff(v_old, v_new, 'status',        :OLD.status,        :NEW.status);
        pkg_audit.diff(v_old, v_new, 'student_id',    :OLD.student_id,    :NEW.student_id);
        pkg_audit.diff(v_old, v_new, 'instructor_id', :OLD.instructor_id, :NEW.instructor_id);
        -- Never the password or its hash: only that it changed
        IF UPDATING('PASSWORD_HASH') AND :OLD.password_hash IS NOT NULL
           AND :OLD.password_hash <> NVL(:NEW.password_hash, '-') THEN
            pkg_audit.diff(v_old, v_new, 'password', '(old)', '(changed)');
        ELSIF UPDATING('PASSWORD_HASH') AND :OLD.password_hash IS NULL AND :NEW.password_hash IS NOT NULL THEN
            pkg_audit.diff(v_old, v_new, 'password', '(none)', '(set)');
        END IF;
        pkg_audit.log('APP_USERS',
                      CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                      'user ' || NVL(:NEW.user_id, :OLD.user_id)
                      || ' ' || NVL(:NEW.username, :OLD.username),
                      v_old, v_new);
    END IF;
END;
/

-- ---------------------------------------------------------------------
-- 4. The history itself cannot be changed
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_log_read_only
BEFORE UPDATE OR DELETE ON Audit_Log
BEGIN
    RAISE_APPLICATION_ERROR(-20501, 'The audit history cannot be changed or deleted.');
END;
/
