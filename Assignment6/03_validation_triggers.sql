-- ============================================================================
-- Script : 03_validation_triggers.sql
-- Purpose: Phase 2 - Row-level BEFORE validation triggers on STUDENTS,
--          ENROLLMENTS, and COURSES (Rules R1, R2, R3, R5, R6, R9, R11).
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_students_validate
-- Table  : STUDENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE
-- Rules  : R1
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_pos  PLS_INTEGER;
    v_dot_pos PLS_INTEGER;
BEGIN
    -- Normalize names and email
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    -- Default status when omitted
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Validate email format: must contain '@' and a '.' after '@'
    IF :NEW.email IS NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Email address cannot be null'
        );
    END IF;

    v_at_pos  := INSTR(:NEW.email, '@');
    v_dot_pos := INSTR(:NEW.email, '.', v_at_pos + 1);

    IF v_at_pos <= 1 OR v_dot_pos <= v_at_pos + 1 OR v_dot_pos = LENGTH(:NEW.email) THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Malformed email address: ' || :NEW.email
        );
    END IF;

    -- Validate allowed status values
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status: ' || :NEW.status
        );
    END IF;
END;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_before_insert
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT
-- Rules  : R2, R3, R11
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
    -- R2: Default enrollment_date and status if not supplied
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Look up student status and GPA (let FK handle missing student_id)
    BEGIN
        SELECT status, NVL(gpa, 0)
          INTO v_student_status, v_student_gpa
          FROM students
         WHERE student_id = :NEW.student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    -- R3: Only students whose status is 'Active' may be enrolled
    IF v_student_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status ' || v_student_status
        );
    END IF;

    -- Look up course code (let FK handle missing course_id)
    BEGIN
        SELECT course_code
          INTO v_course_code
          FROM courses
         WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    -- R11: 500-level courses require a GPA of at least 3.0
    IF REGEXP_LIKE(UPPER(TRIM(v_course_code)), '^[A-Z]+5[0-9]{2}$') AND v_student_gpa < 3.0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student ' || :NEW.student_id || ' has GPA ' || TO_CHAR(v_student_gpa, '0.00') ||
            ' (minimum 3.00 required for ' || v_course_code || ')'
        );
    END IF;
END;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_score
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules  : R5, R6
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: A grade can never be changed on its own, only by changing the score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Cannot update grade without updating score'
        );
    END IF;

    -- R5: Score must be between 0 and 100, rounded to 0.5, and grade derived
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || :NEW.score || ' is outside valid range 0..100'
            );
        END IF;

        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END;
/

-- ============================================================================
-- TRIGGER: trg_courses_protect
-- Table  : COURSES
-- Timing : BEFORE  Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules  : R9
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_total_enrollments  PLS_INTEGER;
    v_active_enrollments PLS_INTEGER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
          INTO v_total_enrollments
          FROM enrollments
         WHERE course_id = :OLD.course_id;

        IF v_total_enrollments > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' still has ' || v_total_enrollments || ' enrollment(s)'
            );
        END IF;
    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
          INTO v_active_enrollments
          FROM enrollments
         WHERE course_id = :OLD.course_id
           AND status = 'Active';

        IF :NEW.max_students < v_active_enrollments THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' has ' || v_active_enrollments ||
                ' Active enrollment(s); cannot reduce max_students to ' || :NEW.max_students
            );
        END IF;
    END IF;
END;
/