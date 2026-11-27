-- ============================================================================
-- File: 04_audit_cascade_triggers.sql
-- Phase 3: Audit, Cascade and Statement-Level Triggers
-- ============================================================================

-- 3.1 trg_enrollments_audit (Rule R7)
/*
TRIGGER: trg_enrollments_audit
Table  : ENROLLMENTS
Timing : AFTER   Level: ROW
Events : INSERT OR UPDATE OR DELETE
Rules  : R7
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action        enrollment_audit.action%TYPE;
    v_enrollment_id enrollment_audit.enrollment_id%TYPE;
    v_student_id    enrollment_audit.student_id%TYPE;
    v_course_id     enrollment_audit.course_id%TYPE;
    v_old_status    enrollment_audit.old_status%TYPE;
    v_new_status    enrollment_audit.new_status%TYPE;
    v_old_score     enrollment_audit.old_score%TYPE;
    v_new_score     enrollment_audit.new_score%TYPE;
    v_old_grade     enrollment_audit.old_grade%TYPE;
    v_new_grade     enrollment_audit.new_grade%TYPE;
BEGIN
    IF INSERTING THEN
        v_action        := 'I';
        v_enrollment_id := :NEW.enrollment_id;
        v_student_id    := :NEW.student_id;
        v_course_id     := :NEW.course_id;
        v_old_status    := NULL;
        v_new_status    := :NEW.status;
        v_old_score     := NULL;
        v_new_score     := :NEW.score;
        v_old_grade     := NULL;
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
        v_new_status    := NULL;
        v_old_score     := :OLD.score;
        v_new_score     := NULL;
        v_old_grade     := :OLD.grade;
        v_new_grade     := NULL;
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
        new_grade,
        changed_by,
        changed_at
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
        v_new_grade,
        USER,
        SYSTIMESTAMP
    );
END trg_enrollments_audit;
/


-- 3.2 trg_students_status_cascade (Rule R8)
/*
TRIGGER: trg_students_status_cascade
Table  : STUDENTS
Timing : AFTER   Level: ROW
Events : UPDATE OF status
Rules  : R8
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET status = 'Dropped'
    WHERE student_id = :OLD.student_id
      AND status = 'Active';

    DBMS_OUTPUT.PUT_LINE(
        'Cascade (R8): Student ' || :OLD.student_id ||
        ' status ' || :OLD.status || ' -> ' || :NEW.status ||
        ': ' || SQL%ROWCOUNT || ' Active enrollment(s) set to Dropped.'
    );
END trg_students_status_cascade;
/


-- 3.3 trg_enrollments_capacity (Rule R4)
/*
TRIGGER: trg_enrollments_capacity
Table  : ENROLLMENTS
Timing : AFTER   Level: STATEMENT
Events : INSERT OR UPDATE OF status
Rules  : R4
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_max_cap     courses.max_students%TYPE;
    v_active_cnt  NUMBER;
BEGIN
    FOR r_full IN (
        SELECT c.course_id,
               c.course_code,
               c.max_students,
               COUNT(e.enrollment_id) AS active_cnt
        FROM courses c
        JOIN enrollments e ON c.course_id = e.course_id
        WHERE e.status = 'Active'
        GROUP BY c.course_id, c.course_code, c.max_students
        HAVING COUNT(e.enrollment_id) > c.max_students
    ) LOOP
        v_course_code := r_full.course_code;
        v_max_cap     := r_full.max_students;
        v_active_cnt  := r_full.active_cnt;

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_cap || ' seats taken'
        );
    END LOOP;
END trg_enrollments_capacity;
/


-- 3.4 trg_enrollments_maintenance (Rule R10)
/*
TRIGGER: trg_enrollments_maintenance
Table  : ENROLLMENTS
Timing : BEFORE   Level: STATEMENT
Events : INSERT OR UPDATE OR DELETE
Rules  : R10
Author : Iribagiza Benitha Laura  ID: 29594
*/
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    /*
    Why STATEMENT level for Rule R10:
    Maintenance mode applies to the entire DML operation/batch as a whole,
    not per individual row. A statement-level trigger checks the flag once
    before any rows are touched, avoiding repeated per-row calls and saving
    work when a multi-row statement is blocked.
    */
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'DML on ENROLLMENTS is blocked while maintenance mode is ON'
        );
    END IF;
END trg_enrollments_maintenance;
/

SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;

SELECT name, type, line, position, text
FROM user_errors
WHERE name IN (
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY name, line, position;