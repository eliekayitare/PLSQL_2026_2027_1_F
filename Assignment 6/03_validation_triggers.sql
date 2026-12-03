SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 2: Row-Level Validation Triggers (BEFORE)
-- ============================================================================

/*
TRIGGER : trg_students_validate
Table   : STUDENTS
Timing  : BEFORE        Level : ROW
Events  : INSERT OR UPDATE
Rules   : R1
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_pos  PLS_INTEGER;
    v_dot_pos PLS_INTEGER;
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    IF :NEW.email IS NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Email cannot be null'
        );
    END IF;

    v_at_pos  := INSTR(:NEW.email, '@');
    v_dot_pos := CASE WHEN v_at_pos > 0 THEN INSTR(:NEW.email, '.', v_at_pos + 1) ELSE 0 END;

    IF v_at_pos = 0 OR v_dot_pos = 0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email format: ' || :NEW.email
        );
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid status: ' || :NEW.status
        );
    END IF;
END;
/

/*
TRIGGER : trg_enrollments_before_insert
Table   : ENROLLMENTS
Timing  : BEFORE        Level : ROW
Events  : INSERT
Rules   : R2, R3, R11
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_num  NUMBER;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    BEGIN
        SELECT status, gpa
          INTO v_status, v_gpa
          FROM students
         WHERE student_id = :NEW.student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    IF v_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' status is ' || v_status
        );
    END IF;

    BEGIN
        SELECT course_code
          INTO v_course_code
          FROM courses
         WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    BEGIN
        v_course_num := TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+'));
    EXCEPTION
        WHEN VALUE_ERROR THEN
            v_course_num := NULL;
    END;

    IF v_course_num IS NOT NULL AND v_course_num >= 500 AND NVL(v_gpa, 0) < 3.0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Course ' || v_course_code || ' requires GPA >= 3.0 (student GPA: ' || NVL(TO_CHAR(v_gpa), 'NULL') || ')'
        );
    END IF;
END;
/

/*
TRIGGER : trg_enrollments_score
Table   : ENROLLMENTS
Timing  : BEFORE        Level : ROW
Events  : INSERT OR UPDATE OF score, grade
Rules   : R5, R6
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
DECLARE
    v_rounded_score enrollments.score%TYPE;
BEGIN
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        IF NVL(:NEW.grade, '##') <> NVL(:OLD.grade, '##') THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Cannot change grade from ' || NVL(:OLD.grade, 'NULL') || ' to ' || NVL(:NEW.grade, 'NULL') || ' without updating score'
            );
        END IF;
    END IF;

    IF :NEW.score IS NULL THEN
        IF UPDATING('GRADE') AND :NEW.grade IS NOT NULL THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Grade must be NULL when score is NULL'
            );
        END IF;
        :NEW.grade := NULL;
    ELSE
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || :NEW.score || ' is outside 0..100'
            );
        END IF;

        v_rounded_score := reg_util_pkg.round_score(:NEW.score);
        :NEW.score      := v_rounded_score;
        :NEW.grade      := reg_util_pkg.letter_grade(v_rounded_score);
    END IF;
END;
/

/*
TRIGGER : trg_courses_protect
Table   : COURSES
Timing  : BEFORE        Level : ROW
Events  : DELETE OR UPDATE OF max_students
Rules   : R9
Author  : Umwali Karima Belyse   ID: 28963
*/
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_any_cnt    NUMBER;
    v_active_cnt NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
          INTO v_any_cnt
          FROM enrollments
         WHERE course_id = :OLD.course_id;

        IF v_any_cnt > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ' || :OLD.course_code || ' has ' || v_any_cnt || ' enrollment(s)'
            );
        END IF;
    END IF;

    IF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
          INTO v_active_cnt
          FROM enrollments
         WHERE course_id = :OLD.course_id
           AND status = 'Active';

        IF :NEW.max_students < v_active_cnt THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'New max_students ' || :NEW.max_students || ' is less than ' || v_active_cnt || ' Active enrollment(s)'
            );
        END IF;
    END IF;
END;
/