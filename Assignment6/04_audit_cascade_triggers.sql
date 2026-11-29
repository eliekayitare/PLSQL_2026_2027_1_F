SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 60 -- ===========================================
    -- TRIGGER : trg_enrollments_audit
    -- Table   : ENROLLMENTS
    -- Timing  : AFTER | Level: ROW
    -- Events  : INSERT OR UPDATE OR DELETE
    -- Rules   : R7
    -- Author  : Nsabimana Gervais | ID: 29193
    -- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER
INSERT
    OR
UPDATE
    OR DELETE ON enrollments FOR EACH ROW
DECLARE v_action enrollment_audit.action %TYPE;
BEGIN IF INSERTING THEN v_action := 'I';
ELSIF UPDATING THEN v_action := 'U';
ELSE v_action := 'D';
END IF;
INSERT INTO enrollment_audit (
        audit_id,
        enrollment_id,
        student_id,
        course_id,
        action,
        old_status,
        new_status,
        old_score,
        new_score,
        old_grade,
        new_grade
    )
VALUES (
        enrollment_audit_seq.NEXTVAL,
        COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
        COALESCE(:NEW.student_id, :OLD.student_id),
        COALESCE(:NEW.course_id, :OLD.course_id),
        v_action,
        :OLD.status,
        :NEW.status,
        :OLD.score,
        :NEW.score,
        :OLD.grade,
        :NEW.grade
    );
END trg_enrollments_audit;
/ SHOW ERRORS -- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER
UPDATE OF status ON students FOR EACH ROW
    WHEN (
        OLD.status = 'Active'
        AND NEW.status <> 'Active'
    ) BEGIN
UPDATE enrollments
SET status = 'Dropped'
WHERE student_id = :NEW.student_id
    AND status = 'Active';
DBMS_OUTPUT.PUT_LINE(
    'Student ' || :NEW.student_id || ': ' || SQL %ROWCOUNT || ' Active enrollment(s) set to Dropped'
);
END trg_students_status_cascade;
/ SHOW ERRORS -- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER
INSERT
    OR
UPDATE OF status ON enrollments BEGIN FOR r IN (
        SELECT c.course_code,
            c.max_students,
            COUNT(*) AS active_count
        FROM enrollments e
            JOIN courses c ON c.course_id = e.course_id
        WHERE e.status = 'Active'
        GROUP BY c.course_code,
            c.max_students
        HAVING COUNT(*) > c.max_students
        ORDER BY c.course_code
    ) LOOP trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        r.course_code || ' has ' || r.active_count || ' of ' || r.max_students || ' seats taken'
    );
END LOOP;
END trg_enrollments_capacity;
/ SHOW ERRORS -- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance BEFORE
INSERT
    OR
UPDATE
    OR DELETE ON enrollments BEGIN -- A statement-level trigger is the right level because maintenance mode is a
    -- decision about the whole statement, not about any single row. It needs no
    -- :OLD or :NEW value, it is checked once before any row is touched (so the
    -- statement is stopped even when it would affect zero rows or millions of
    -- rows), and it costs one check per statement instead of one per row.
    IF trg_support_pkg.is_maintenance_mode THEN trg_support_pkg.raise_error(
        trg_support_pkg.c_err_maintenance_mode,
        'changes to ENROLLMENTS are not allowed now'
    );
END IF;
END trg_enrollments_maintenance;
/ SHOW ERRORS COLUMN trigger_name FORMAT A32 COLUMN table_name FORMAT A12 COLUMN trigger_type FORMAT A18 COLUMN triggering_event FORMAT A32 COLUMN object_name FORMAT A32
SELECT trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM user_triggers
ORDER BY table_name,
    trigger_name;
SELECT object_name,
    object_type,
    status
FROM user_objects
WHERE object_type = 'TRIGGER'
ORDER BY object_name;