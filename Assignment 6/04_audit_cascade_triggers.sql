SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 3: Audit, Cascade and Statement-Level Triggers
-- ============================================================================

/*
TRIGGER : trg_enrollments_audit
Table   : ENROLLMENTS
Timing  : AFTER         Level : ROW
Events  : INSERT OR UPDATE OR DELETE
Rules   : R7
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
    ELSIF UPDATING THEN
        v_action := 'U';
    ELSIF DELETING THEN
        v_action := 'D';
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
        NVL(:NEW.enrollment_id, :OLD.enrollment_id),
        NVL(:NEW.student_id, :OLD.student_id),
        NVL(:NEW.course_id, :OLD.course_id),
        v_action,
        :OLD.status,
        :NEW.status,
        :OLD.score,
        :NEW.score,
        :OLD.grade,
        :NEW.grade
    );
END;
/

/*
TRIGGER : trg_students_status_cascade
Table   : STUDENTS
Timing  : AFTER         Level : ROW
Events  : UPDATE OF status
Rules   : R8
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NVL(NEW.status, 'Active') <> 'Active')
BEGIN
    UPDATE enrollments
       SET status = 'Dropped'
     WHERE student_id = :NEW.student_id
       AND status = 'Active';

    DBMS_OUTPUT.PUT_LINE(
        'Cascade R8: Student ' || :NEW.student_id ||
        ' status changed to ' || :NEW.status ||
        '; ' || SQL%ROWCOUNT || ' Active enrollment(s) set to Dropped.'
    );
END;
/

/*
TRIGGER : trg_enrollments_capacity
Table   : ENROLLMENTS
Timing  : AFTER         Level : STATEMENT
Events  : INSERT OR UPDATE OF status
Rules   : R4
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_active_cnt  NUMBER;
    v_max_stud    courses.max_students%TYPE;
BEGIN
    SELECT course_code, active_enrollments, max_students
      INTO v_course_code, v_active_cnt, v_max_stud
      FROM (
          SELECT c.course_code,
                 COUNT(e.enrollment_id) AS active_enrollments,
                 c.max_students
            FROM courses c
            JOIN enrollments e
              ON e.course_id = c.course_id
           WHERE e.status = 'Active'
           GROUP BY c.course_code, c.max_students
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
END;
/

/*
TRIGGER : trg_enrollments_maintenance
Table   : ENROLLMENTS
Timing  : BEFORE        Level : STATEMENT
Events  : INSERT OR UPDATE OR DELETE
Rules   : R10
Author  : Umwali Karima Belyse   ID: 28963
*/
-- Statement-level trigger is right here because maintenance mode blocks the
-- entire DML statement once up front without running per-row work first.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'DML blocked while maintenance mode is ON'
        );
    END IF;
END;
/


CREATE OR REPLACE TRIGGER trg_temp_cap_row
BEFORE INSERT OR UPDATE OF status ON enrollments
FOR EACH ROW
DECLARE
    v_cnt NUMBER;
BEGIN
    SELECT COUNT(*)
      INTO v_cnt
      FROM enrollments
     WHERE course_id = :NEW.course_id
       AND status = 'Active';

    IF v_cnt >= 20 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'Row-level mutating test');
    END IF;
END;
/

-- Run an INSERT ... SELECT to trigger ORA-04091
INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
SELECT 9999, 1001, course_id, SYSDATE, 'Active'
  FROM courses
 WHERE ROWNUM = 1;

 DROP TRIGGER trg_temp_cap_row;