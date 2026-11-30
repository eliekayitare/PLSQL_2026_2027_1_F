-- =============================================================================
-- SCRIPT  : 04_audit_cascade_triggers.sql
-- PURPOSE : Phase 3 - Audit, Cascade, and Statement-Level Triggers
-- RULES   : R4, R7, R8, R10
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

-- =============================================================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON ENROLLMENTS
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
        INSERT INTO ENROLLMENT_AUDIT (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        ) VALUES (
            ENROLLMENT_AUDIT_SEQ.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            NULL, :NEW.status, NULL, :NEW.score, NULL, :NEW.grade,
            USER, SYSTIMESTAMP
        );
    ELSIF UPDATING THEN
        v_action := 'U';
        INSERT INTO ENROLLMENT_AUDIT (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        ) VALUES (
            ENROLLMENT_AUDIT_SEQ.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade,
            USER, SYSTIMESTAMP
        );
    ELSIF DELETING THEN
        v_action := 'D';
        INSERT INTO ENROLLMENT_AUDIT (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        ) VALUES (
            ENROLLMENT_AUDIT_SEQ.NEXTVAL, :OLD.enrollment_id, :OLD.student_id, :OLD.course_id, v_action,
            :OLD.status, NULL, :OLD.score, NULL, :OLD.grade, NULL,
            USER, SYSTIMESTAMP
        );
    END IF;
END;
/

-- =============================================================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON STUDENTS
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE ENROLLMENTS
    SET status = 'Dropped'
    WHERE student_id = :NEW.student_id
      AND status = reg_constants_pkg.c_status_active;

    DBMS_OUTPUT.PUT_LINE(
        'Cascade R8: Student ' || :NEW.student_id || ' changed from Active to ' ||
        :NEW.status || ' -> ' || SQL%ROWCOUNT || ' enrollment(s) set to Dropped.'
    );
END;
/

-- =============================================================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON ENROLLMENTS
DECLARE
    v_course_code COURSES.course_code%TYPE;
    v_active_cnt  NUMBER;
    v_max_seats   COURSES.max_students%TYPE;
BEGIN
    SELECT c.course_code, COUNT(e.enrollment_id), c.max_students
    INTO v_course_code, v_active_cnt, v_max_seats
    FROM COURSES c
    JOIN ENROLLMENTS e ON c.course_id = e.course_id
    WHERE e.status = reg_constants_pkg.c_status_active
    GROUP BY c.course_id, c.course_code, c.max_students
    HAVING COUNT(e.enrollment_id) > c.max_students
    FETCH FIRST 1 ROW ONLY;

    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_seats || ' seats taken'
    );
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL; -- All courses are within max_students capacity
END;
/

-- =============================================================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
/*
 * DESIGN NOTE (Why Statement-Level for R10):
 * Maintenance mode applies globally to the ENROLLMENTS table as a whole rather
 * than depending on individual row column values (:NEW / :OLD). Checking
 * trg_support_pkg.is_maintenance_mode once at BEFORE STATEMENT level immediately
 * blocks the entire DML statement before any row-level validation, cascade, or
 * audit work begins—avoiding redundant per-row checks and failing fast even on
 * multi-row or zero-row statements.
 */
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON ENROLLMENTS
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Modifications to ENROLLMENTS are blocked while maintenance mode is ON'
        );
    END IF;
END;
/