-- ============================================================================
-- SCRIPT  : 03_validation_triggers.sql
-- PURPOSE : Phase 2 - Row-Level BEFORE Validation Triggers
-- MODULE  : Registrar Module 2.0 - Triggers
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_students_validate
-- Table  : STUDENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE
-- Rules  : R1
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    -- 1. Normalize first and last names (trimmed & proper case) and lowercase email
    IF :NEW.first_name IS NOT NULL THEN
        :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    END IF;

    IF :NEW.last_name IS NOT NULL THEN
        :NEW.last_name := INITCAP(TRIM(:NEW.last_name));
    END IF;

    IF :NEW.email IS NOT NULL THEN
        :NEW.email := LOWER(TRIM(:NEW.email));
    END IF;

    -- 2. Default missing status to 'Active' (using reg_constants_pkg)
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- 3. Validate email format: must contain '@' and at least one '.' after '@'
    IF :NEW.email IS NULL
       OR INSTR(:NEW.email, '@') <= 1
       OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) <= INSTR(:NEW.email, '@') + 1
       OR INSTR(:NEW.email, '.', -1) = LENGTH(:NEW.email) THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid e-mail format "' || NVL(:NEW.email, 'NULL') || '"'
        );
    END IF;

    -- 4. Validate student status against allowed domain
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status "' || :NEW.status || '"'
        );
    END IF;
END trg_students_validate;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_before_insert
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT
-- Rules  : R2, R3, R11
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_stu_status  students.status%TYPE;
    v_stu_gpa     students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    -- 1. Populate default enrollment_date and status if omitted (Rule R2)
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- 2. Lookup student status & GPA (FK handles unknown student_id)
    BEGIN
        SELECT status, gpa
        INTO v_stu_status, v_stu_gpa
        FROM students
        WHERE student_id = :NEW.student_id;

        -- Rule R3: Only Active students may enroll
        IF v_stu_status <> reg_constants_pkg.c_status_active THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_student_not_active,
                'Student ' || :NEW.student_id || ' has status ' || v_stu_status
            );
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL; -- Let database Foreign Key constraint handle missing parent
    END;

    -- 3. Lookup course_code and check 500-level GPA prerequisite (Rule R11)
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = :NEW.course_id;

        IF REGEXP_SUBSTR(v_course_code, '[0-9]') = reg_constants_pkg.c_level_500_digit THEN
            IF NVL(v_stu_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level THEN
                trg_support_pkg.raise_error(
                    trg_support_pkg.c_err_gpa_too_low,
                    'Course ' || v_course_code || ' requires GPA >= ' ||
                    TO_CHAR(reg_constants_pkg.c_min_gpa_500_level, 'FM0.00') ||
                    ' (student GPA: ' || TO_CHAR(NVL(v_stu_gpa, 0), 'FM0.00') || ')'
                );
            END IF;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL; -- Let database Foreign Key constraint handle missing parent
    END;
END trg_enrollments_before_insert;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_score
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules  : R5, R6
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- Rule R6: Reject direct grade updates when score itself was not updated
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Cannot update GRADE directly on enrollment ' || :OLD.enrollment_id
        );
    END IF;

    -- Rule R5: Validate score range [0, 100], round to nearest 0.5, derive grade
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        IF :NEW.score < reg_constants_pkg.c_min_score
           OR :NEW.score > reg_constants_pkg.c_max_score THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || :NEW.score || ' is outside [' ||
                reg_constants_pkg.c_min_score || ', ' ||
                reg_constants_pkg.c_max_score || ']'
            );
        END IF;

        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END trg_enrollments_score;
/

-- ============================================================================
-- TRIGGER: trg_courses_protect
-- Table  : COURSES
-- Timing : BEFORE  Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules  : R9
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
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
                :OLD.course_code || ' has ' || v_active_enrollments ||
                ' Active enrollments (attempted max_students: ' || :NEW.max_students || ')'
            );
        END IF;
    END IF;
END trg_courses_protect;
/

-- Quick verification query confirming all 4 Phase 2 triggers are ENABLED & VALID
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY trigger_name;