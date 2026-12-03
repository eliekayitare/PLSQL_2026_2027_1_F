-- ============================================================
-- SCRIPT: 04_audit_cascade_triggers.sql
-- PROJECT: Guarding the Registrar Data - Triggers
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 3 - Audit, Cascade and Statement-Level Triggers
-- ============================================================

SET SERVEROUTPUT ON;

-- ============================================================
-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        ) VALUES (
            enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            NULL, :NEW.status, NULL, :NEW.score, NULL, :NEW.grade,
            USER, SYSTIMESTAMP
        );
    ELSIF UPDATING THEN
        v_action := 'U';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        ) VALUES (
            enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade,
            USER, SYSTIMESTAMP
        );
    ELSIF DELETING THEN
        v_action := 'D';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        ) VALUES (
            enrollment_audit_seq.NEXTVAL, :OLD.enrollment_id, :OLD.student_id, :OLD.course_id, v_action,
            :OLD.status, NULL, :OLD.score, NULL, :OLD.grade, NULL,
            USER, SYSTIMESTAMP
        );
    END IF;
END trg_enrollments_audit;
/

-- ============================================================
-- TRIGGER: trg_students_status_cascade
-- Table  : STUDENTS
-- Timing : AFTER  Level: ROW (with WHEN clause)
-- Events : UPDATE OF status
-- Rules  : R8
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status != 'Active')
BEGIN
    UPDATE enrollments
    SET status = 'Dropped'
    WHERE student_id = :NEW.student_id
      AND status = reg_constants_pkg.c_status_active;

    DBMS_OUTPUT.PUT_LINE(
        'Cascade (R8): Student ' || :NEW.student_id || ' status changed to ' ||
        :NEW.status || ' -> ' || SQL%ROWCOUNT || ' active enrollment(s) set to Dropped.'
    );
END trg_students_status_cascade;
/

-- ============================================================
-- TRIGGER: trg_enrollments_capacity
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules  : R4
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_active_cnt  NUMBER;
    v_max_seats   courses.max_students%TYPE;
BEGIN
    -- Statement-level trigger safely queries ENROLLMENTS without ORA-04091
    SELECT c.course_code, COUNT(e.enrollment_id), c.max_students
    INTO v_course_code, v_active_cnt, v_max_seats
    FROM courses c
    JOIN enrollments e ON c.course_id = e.course_id
    WHERE e.status = reg_constants_pkg.c_status_active
    GROUP BY c.course_id, c.course_code, c.max_students
    HAVING COUNT(e.enrollment_id) > c.max_students
    FETCH FIRST 1 ROW ONLY;

    -- If a violating course was found, raise error (undoes entire statement)
    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_seats || ' seats taken'
    );
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        -- All courses are within capacity
        NULL;
END trg_enrollments_capacity;
/

-- ============================================================
-- TRIGGER: trg_enrollments_maintenance
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R10
-- Author : Mark Rwabuneza | ID: 28750
--
-- Why Statement-Level is the Right Choice for Rule R10:
-- 1. Fail-Fast Performance: Maintenance mode is a global system flag
--    independent of individual row values. Checking it once BEFORE
--    the statement executes immediately blocks the operation without
--    wasting work firing row-level validation triggers on every row.
-- 2. Zero-Row DML Protection: Even if an UPDATE or DELETE affects
--    0 rows, a statement-level trigger still fires and enforces the
--    maintenance lock.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Changes to ENROLLMENTS are blocked while maintenance mode is ON'
        );
    END IF;
END trg_enrollments_maintenance;
/

-- CREATE OR REPLACE TRIGGER trg_test_mutating
-- BEFORE INSERT ON enrollments
-- FOR EACH ROW
-- DECLARE
--     v_cnt NUMBER;
-- BEGIN
--     SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE course_id = :NEW.course_id;
-- END;
-- /

-- INSERT INTO enrollments (enrollment_id, student_id, course_id)
-- SELECT 9999, 1010, 103 FROM dual;

-- Drop temporary trigger immediately after taking your screenshot!
-- DROP TRIGGER trg_test_mutating;