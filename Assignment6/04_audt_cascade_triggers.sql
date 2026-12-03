-- ============================================================================
-- Script : 04_audit_cascade_triggers.sql
-- Purpose: Phase 3 - Audit trail, cascading student status update, and
--          statement-level capacity & maintenance triggers (Rules R4, R7, R8, R10).
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER   Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
-- ============================================================================
-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER   Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action        CHAR(1);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_student_id    enrollments.student_id%TYPE;
    v_course_id     enrollments.course_id%TYPE;
    v_old_status    enrollments.status%TYPE;
    v_new_status    enrollments.status%TYPE;
    v_old_score     enrollments.score%TYPE;
    v_new_score     enrollments.score%TYPE;
    v_old_grade     enrollments.grade%TYPE;
    v_new_grade     enrollments.grade%TYPE;
BEGIN
    IF INSERTING THEN
        v_action        := 'I';
        v_enrollment_id := :NEW.enrollment_id;
        v_student_id    := :NEW.student_id;
        v_course_id     := :NEW.course_id;
        v_new_status    := :NEW.status;
        v_new_score     := :NEW.score;
        v_new_grade     := :NEW.grade;
    ELSIF UPDATING THEN
        v_action        := 'U';
        v_enrollment_id := :NEW.enrollment_id;
        v_student_id    := :NEW.student_id;
        v_course_id     := :NEW.course_id;
        v_old_status    := :OLD.status;
        v_new_status    := :NEW.status;
        v_old_score     := :OLD.score;
        v_new_score     := :NEW.score;
        v_old_grade     := :OLD.grade;
        v_new_grade     := :NEW.grade;
    ELSIF DELETING THEN
        v_action        := 'D';
        v_enrollment_id := :OLD.enrollment_id;
        v_student_id    := :OLD.student_id;
        v_course_id     := :OLD.course_id;
        v_old_status    := :OLD.status;
        v_old_score     := :OLD.score;
        v_old_grade     := :OLD.grade;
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
    ) VALUES (
        enrollment_audit_seq.NEXTVAL,
        v_enrollment_id,
        v_student_id,
        v_course_id,
        v_action,
        v_old_status,
        v_new_status,
        v_old_score,
        v_new_score,
        v_old_grade,
        v_new_grade
    );
END;
/
-- ============================================================================
-- TRIGGER: trg_students_status_cascade
-- Table  : STUDENTS
-- Timing : AFTER   Level: ROW (WHEN OLD.status = 'Active' AND NEW.status <> 'Active')
-- Events : UPDATE OF status
-- Rules  : R8
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
       SET status = 'Dropped'
     WHERE student_id = :NEW.student_id
       AND status = 'Active';

    DBMS_OUTPUT.PUT_LINE(
        'Cascade (R8): Student ' || :NEW.student_id || ' changed from Active to ' ||
        :NEW.status || ' -> ' || SQL%ROWCOUNT || ' enrollment(s) set to Dropped.'
    );
END;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_capacity
-- Table  : ENROLLMENTS
-- Timing : AFTER   Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules  : R4
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_active_cnt  PLS_INTEGER;
    v_max_seats   courses.max_students%TYPE;
BEGIN
    SELECT c.course_code, COUNT(e.enrollment_id), c.max_students
      INTO v_course_code, v_active_cnt, v_max_seats
      FROM courses c
      JOIN enrollments e ON c.course_id = e.course_id
     WHERE e.status = 'Active'
     GROUP BY c.course_id, c.course_code, c.max_students
    HAVING COUNT(e.enrollment_id) > c.max_students
     FETCH FIRST 1 ROW ONLY;

    -- If a row is returned, capacity was exceeded; raise error to undo statement
    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_seats || ' seats taken'
    );
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL; -- All courses are within max_students capacity
END;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_maintenance
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R10
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
-- Design Note: A statement-level BEFORE trigger is the right level for Rule R10
-- because maintenance mode is a global system flag independent of individual row
-- values. Checking it once before the statement starts avoids redundant per-row
-- evaluations on bulk DML and immediately blocks the operation before any row
-- locks or row-level triggers are processed.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Operation blocked while maintenance mode is active'
        );
    END IF;
END;
/
