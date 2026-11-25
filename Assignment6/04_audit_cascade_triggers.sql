-- ============================================================================
-- FILE: 04_audit_cascade_triggers.sql
-- Purpose: Audit trail, status cascade, capacity check, and maintenance mode
--          triggers (R4, R7, R8, R10).
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
    v_enr_id enrollments.enrollment_id%TYPE;
    v_stu_id enrollments.student_id%TYPE;
    v_crs_id enrollments.course_id%TYPE;
BEGIN
    IF INSERTING THEN
        v_action := 'I';
        v_enr_id := :NEW.enrollment_id;
        v_stu_id := :NEW.student_id;
        v_crs_id := :NEW.course_id;
    ELSIF UPDATING THEN
        v_action := 'U';
        v_enr_id := :NEW.enrollment_id;
        v_stu_id := :NEW.student_id;
        v_crs_id := :NEW.course_id;
    ELSE
        v_action := 'D';
        v_enr_id := :OLD.enrollment_id;
        v_stu_id := :OLD.student_id;
        v_crs_id := :OLD.course_id;
    END IF;

    INSERT INTO enrollment_audit (
        audit_id, enrollment_id, student_id, course_id, action,
        old_status, new_status, old_score, new_score, old_grade, new_grade,
        changed_by, changed_at
    ) VALUES (
        enrollment_audit_seq.NEXTVAL, v_enr_id, v_stu_id, v_crs_id, v_action,
        :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade,
        USER, SYSTIMESTAMP
    );
END trg_enrollments_audit;
/

-- TRIGGER: trg_students_status_cascade
-- Table  : STUDENTS
-- Timing : AFTER  Level: ROW (WHEN :OLD.status = 'Active' AND :NEW.status <> 'Active')
-- Events : UPDATE OF status
-- Rules  : R8
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
       SET status = 'Dropped'
     WHERE student_id = :NEW.student_id
       AND status = 'Active';

    DBMS_OUTPUT.PUT_LINE('Cascade: set ' || SQL%ROWCOUNT
                         || ' Active enrollment(s) to Dropped for student ' || :NEW.student_id);
END trg_students_status_cascade;
/

-- TRIGGER: trg_enrollments_capacity
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules  : R4
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_max_stud    courses.max_students%TYPE;
    v_active_cnt  NUMBER;
BEGIN
    SELECT course_code, max_students, active_cnt
      INTO v_course_code, v_max_stud, v_active_cnt
      FROM (
          SELECT c.course_code,
                 c.max_students,
                 COUNT(e.enrollment_id) AS active_cnt
            FROM courses c
            JOIN enrollments e
              ON c.course_id = e.course_id
           WHERE e.status = 'Active'
           GROUP BY c.course_id, c.course_code, c.max_students
          HAVING COUNT(e.enrollment_id) > c.max_students
           ORDER BY c.course_code
      )
     WHERE ROWNUM = 1;

    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_stud || ' seats taken'
    );
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL;
END trg_enrollments_capacity;
/

-- TRIGGER: trg_enrollments_maintenance
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R10
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- Statement level is appropriate because maintenance mode is a statement-wide
-- lock on ENROLLMENTS, so rejecting the statement immediately avoids running
-- row-level triggers or DML on every row before failing.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'DML blocked on ENROLLMENTS'
        );
    END IF;
END trg_enrollments_maintenance;
/