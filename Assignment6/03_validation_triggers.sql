
-- =====================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- Course: INSY 8311 - Database Development with PL/SQL
-- Assignment 6: Guarding the Registrar Data - Triggers
-- Phase 2: Row-Level Validation Triggers
-- Student Name: Umuhire Sangwa Thania
-- Student ID: 29314
-- File: 03_validation_triggers.sql
-- =====================================================


-- =====================================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =====================================================

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    -- Format student names and email
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name := INITCAP(TRIM(:NEW.last_name));
    :NEW.email := LOWER(TRIM(:NEW.email));

    -- Set default status
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Validate email and student status
    IF :NEW.email IS NOT NULL AND
       (
           INSTR(:NEW.email, '@') = 0
           OR INSTR(
               :NEW.email,
               '.',
               INSTR(:NEW.email, '@') + 1
           ) = 0
       )
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email address'
        );
    END IF;

    IF :NEW.status NOT IN (
        'Active',
        'Inactive',
        'Suspended',
        'Graduated'
    ) THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status'
        );
    END IF;
END;
/


-- =====================================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =====================================================

CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Set default values
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Get student information
    SELECT status, gpa
    INTO v_status, v_gpa
    FROM students
    WHERE student_id = :NEW.student_id;

    -- Only Active students can enroll
    IF v_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ID: ' || :NEW.student_id
        );
    END IF;

    -- Get course code
    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = :NEW.course_id;

    -- Check GPA for 500-level courses
    IF REGEXP_LIKE(v_course_code, '5[0-9][0-9]$')
       AND (v_gpa IS NULL OR v_gpa < 3.0)
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student ID: ' || :NEW.student_id
        );
    END IF;
END;
/


-- =====================================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =====================================================

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade
ON enrollments
FOR EACH ROW
BEGIN
    -- Prevent changing grade without changing score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        IF :NEW.grade <> :OLD.grade
           OR (:NEW.grade IS NULL AND :OLD.grade IS NOT NULL)
           OR (:NEW.grade IS NOT NULL AND :OLD.grade IS NULL)
        THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_grade_change,
                'Update the score instead'
            );
        END IF;
    END IF;

    -- Check score range
    IF :NEW.score IS NOT NULL THEN

        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100'
            );
        END IF;

        -- Round score and calculate grade
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);

    ELSE
        :NEW.grade := NULL;
    END IF;
END;
/


-- =====================================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =====================================================

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students
ON courses
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    IF DELETING THEN

        -- Check whether course has enrollments
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ID: ' || :OLD.course_id
            );
        END IF;

    ELSIF UPDATING('MAX_STUDENTS') THEN

        -- Count Active enrollments
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = :OLD.course_id
        AND status = 'Active';

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Course ID: ' || :OLD.course_id
            );
        END IF;
    END IF;
END;
/


-- =====================================================
-- VERIFY ALL FOUR TRIGGERS
-- =====================================================

SELECT
    trigger_name,
    table_name,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY trigger_name;


-- =====================================================
-- END OF PHASE 2
-- =====================================================
