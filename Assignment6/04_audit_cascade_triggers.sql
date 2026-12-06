
-- Assignment 6: Audit and Cascade Triggers
-- Author: Melissa Fred
-- Student ID: 20251SEN184

-- R7: Audit every enrollment INSERT, UPDATE and DELETE
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id,
            action, old_status, new_status,
            old_score, new_score, old_grade, new_grade
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id,
            :NEW.student_id, :NEW.course_id, 'I',
            NULL, :NEW.status, NULL, :NEW.score,
            NULL, :NEW.grade
        );

    ELSIF UPDATING THEN
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id,
            action, old_status, new_status,
            old_score, new_score, old_grade, new_grade
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id,
            :NEW.student_id, :NEW.course_id, 'U',
            :OLD.status, :NEW.status, :OLD.score, :NEW.score,
            :OLD.grade, :NEW.grade
        );

    ELSIF DELETING THEN
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id,
            action, old_status, new_status,
            old_score, new_score, old_grade, new_grade
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL, :OLD.enrollment_id,
            :OLD.student_id, :OLD.course_id, 'D',
            :OLD.status, NULL, :OLD.score, NULL,
            :OLD.grade, NULL
        );
    END IF;
END;
/

-- R8: Drop active enrollments when a student leaves Active status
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
        'Enrollments dropped: ' || SQL%ROWCOUNT
    );
END;
/

-- R9: Protect courses from deletion or reduced capacity
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course has enrollments'
            );
        END IF;

    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = :OLD.course_id
          AND status = 'Active';

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Active enrollment count is ' || v_count
            );
        END IF;
    END IF;
END;
/

-- R4: Check course capacity after enrollment statements
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_id courses.course_id%TYPE;
BEGIN
    FOR rec IN (
        SELECT c.course_id
        FROM courses c
        JOIN enrollments e ON e.course_id = c.course_id
        WHERE e.status = 'Active'
        GROUP BY c.course_id, c.max_students
        HAVING COUNT(*) > c.max_students
    )
    LOOP
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'Course ID ' || rec.course_id || ' is over capacity'
        );
    END LOOP;
END;
/

-- R10: Block enrollment changes during maintenance
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Maintenance mode is ON'
        );
    END IF;
END;
/
