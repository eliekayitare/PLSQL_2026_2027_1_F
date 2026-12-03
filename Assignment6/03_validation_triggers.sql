-- ============================================================
-- SCRIPT: 03_validation_triggers.sql
-- PROJECT: Guarding the Registrar Data - Triggers
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 2 - Row-Level Validation Triggers (BEFORE)
-- ============================================================

SET SERVEROUTPUT ON;

-- ============================================================
-- TRIGGER: trg_students_validate
-- Table  : STUDENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE
-- Rules  : R1
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    -- Clean names and email (Rule R1)
    IF :NEW.first_name IS NOT NULL THEN
        :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    END IF;

    IF :NEW.last_name IS NOT NULL THEN
        :NEW.last_name := INITCAP(TRIM(:NEW.last_name));
    END IF;

    IF :NEW.email IS NOT NULL THEN
        :NEW.email := LOWER(TRIM(:NEW.email));
    END IF;

    -- Default status to 'Active' when missing
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- Validate email format: must contain '@' and a '.' after '@'
    IF :NEW.email IS NULL OR NOT REGEXP_LIKE(:NEW.email, '^[^@]+@[^@]+\.[^@]+$') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email address "' || NVL(:NEW.email, 'NULL') || '"'
        );
    END IF;

    -- Validate allowed status values
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status "' || :NEW.status || '"'
        );
    END IF;
END trg_students_validate;
/

-- ============================================================
-- TRIGGER: trg_enrollments_before_insert
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT
-- Rules  : R2, R3, R11
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
    -- Rule R2: Default enrollment_date and status when omitted
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- Look up student status & GPA (FK handles unknown student_id)
    SELECT status, gpa
    INTO v_student_status, v_student_gpa
    FROM students
    WHERE student_id = :NEW.student_id;

    -- Rule R3: Only Active students may enroll
    IF v_student_status != reg_constants_pkg.c_status_active THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status ' || v_student_status
        );
    END IF;

    -- Look up course_code (FK handles unknown course_id)
    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = :NEW.course_id;

    -- Rule R11: 500-level courses require GPA >= 3.0
    IF REGEXP_LIKE(v_course_code, '[A-Za-z]+5[0-9]{2}') THEN
        IF v_student_gpa IS NULL OR v_student_gpa < reg_constants_pkg.c_min_gpa_500 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_gpa_too_low,
                v_course_code || ' requires GPA >= ' ||
                TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM90.0') ||
                ' (student GPA: ' || NVL(TO_CHAR(v_student_gpa, 'FM90.00'), 'NULL') || ')'
            );
        END IF;
    END IF;
END trg_enrollments_before_insert;
/

-- ============================================================
-- TRIGGER: trg_enrollments_score
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules  : R5, R6
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- Rule R6: Grade cannot be updated independently without changing score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Cannot manually modify grade without updating score'
        );
    END IF;

    -- Rule R5: Validate score bounds [0, 100], round to 0.5, and derive grade
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        IF :NEW.score < reg_constants_pkg.c_min_score OR :NEW.score > reg_constants_pkg.c_max_score THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || :NEW.score || ' is outside 0-100'
            );
        END IF;

        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END trg_enrollments_score;
/

-- ============================================================
-- TRIGGER: trg_courses_protect
-- Table  : COURSES
-- Timing : BEFORE  Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules  : R9
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_total_enrollments  NUMBER;
    v_active_enrollments NUMBER;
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
          AND status = reg_constants_pkg.c_status_active;

        IF :NEW.max_students < v_active_enrollments THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' currently has ' || v_active_enrollments || ' active enrollments'
            );
        END IF;
    END IF;
END trg_courses_protect;