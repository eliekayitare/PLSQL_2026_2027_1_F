
-- Assignment 6: Validation Triggers
-- Author: Melissa Fred
-- Student ID: 20251SEN184

-- R1: Validate and format student information
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    IF :NEW.email IS NOT NULL THEN
        :NEW.email := LOWER(TRIM(:NEW.email));

        IF INSTR(:NEW.email, '@') = 0
           OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0
        THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_student,
                'Email format is invalid'
            );
        END IF;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    ELSIF :NEW.status NOT IN
        ('Active', 'Inactive', 'Suspended', 'Graduated')
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status'
        );
    END IF;
END;
/

-- R2, R3, R11: Validate new enrollments
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    SELECT status, gpa
    INTO v_student_status, v_student_gpa
    FROM students
    WHERE student_id = :NEW.student_id;

    IF v_student_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student must be Active'
        );
    END IF;

    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = :NEW.course_id;

    IF v_course_code LIKE 'CS5%'
       AND NVL(v_student_gpa, 0) < 3.0
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student GPA is below 3.0'
        );
    END IF;
END;
/

-- R5, R6: Validate scores and derive grades
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        IF NVL(:NEW.grade, '~') <> NVL(:OLD.grade, '~') THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Update the score to change the grade'
            );
        END IF;
    END IF;

    IF :NEW.score IS NOT NULL THEN
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100'
            );
        END IF;

        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        :NEW.grade := NULL;
    END IF;
END;
/
