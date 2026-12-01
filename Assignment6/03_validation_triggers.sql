
-- ============================================================
-- - Triggers
-- Phase 2: Row-Level Validation Triggers
-- ============================================================

SET SERVEROUTPUT ON;
SET FEEDBACK ON;

-- ============================================================
-- TRIGGER 1: TRG_STUDENTS_VALIDATE
-- Table: STUDENTS
-- Timing: BEFORE | Level: ROW
-- Events: INSERT OR UPDATE
-- Rules: R1
-- ============================================================

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_email_at NUMBER;
    v_email_dot NUMBER;
BEGIN
    -- Format names correctly
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- Store email in lowercase
    :NEW.email := LOWER(TRIM(:NEW.email));

    -- Default missing status
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    ELSE
        :NEW.status := INITCAP(TRIM(:NEW.status));
    END IF;

    -- Check email format
    v_email_at := INSTR(:NEW.email, '@');

    IF v_email_at > 1 THEN
        v_email_dot := INSTR(:NEW.email, '.', v_email_at + 1);
    ELSE
        v_email_dot := 0;
    END IF;

    IF :NEW.email IS NULL
       OR v_email_at <= 1
       OR v_email_dot <= v_email_at + 1
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student email'
        );
    END IF;

    -- Check allowed student statuses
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

SHOW ERRORS TRIGGER trg_students_validate;


-- ============================================================
-- TRIGGER 2: TRG_ENROLLMENTS_BEFORE_INSERT
-- Table: ENROLLMENTS
-- Timing: BEFORE | Level: ROW
-- Events: INSERT
-- Rules: R2, R3, R11
-- ============================================================

CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
    v_course_level   NUMBER;
BEGIN
    -- Supply default enrollment date and status
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Get student information and course code
    SELECT s.status, s.gpa, c.course_code
    INTO v_student_status, v_student_gpa, v_course_code
    FROM students s
    CROSS JOIN courses c
    WHERE s.student_id = :NEW.student_id
      AND c.course_id = :NEW.course_id;

    -- R3: Only Active students can enroll
    IF UPPER(TRIM(v_student_status)) <> 'ACTIVE' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' is not Active'
        );
    END IF;

    -- Extract the numeric course level
    v_course_level :=
        TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+'));

    -- R11: 500-level courses require GPA >= 3.0
    IF v_course_level >= 500
       AND v_course_level < 600
       AND NVL(v_student_gpa, 0) < 3.0
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student GPA is below 3.0 for ' || v_course_code
        );
    END IF;
END;
/

SHOW ERRORS TRIGGER trg_enrollments_before_insert;


-- ============================================================
-- TRIGGER 3: TRG_ENROLLMENTS_SCORE
-- Table: ENROLLMENTS
-- Timing: BEFORE | Level: ROW
-- Events: INSERT OR UPDATE OF score, grade
-- Rules: R5, R6
-- ============================================================

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: Grade cannot be changed without changing score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Grade cannot be changed without changing score'
        );
    END IF;

    -- R5: A NULL score must have a NULL grade
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        -- R5: Score must be between 0 and 100
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100'
            );
        END IF;

        -- Round score and calculate its grade
        :NEW.score := reg_util_pkg.round_score(:NEW.score);

        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END;
/

SHOW ERRORS TRIGGER trg_enrollments_score;


-- ============================================================
-- TRIGGER 4: TRG_COURSES_PROTECT
-- Table: COURSES
-- Timing: BEFORE | Level: ROW
-- Events: DELETE OR UPDATE OF max_students
-- Rules: R9
-- ============================================================

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_enrollment_count NUMBER;
BEGIN
    -- R9: A course with enrollments cannot be deleted
    IF DELETING THEN
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_enrollment_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ' || :OLD.course_code ||
                ' still has enrollments'
            );
        END IF;
    END IF;

    -- R9: Capacity cannot be lower than active enrollments
    IF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id
          AND UPPER(status) = 'ACTIVE';

        IF :NEW.max_students < v_enrollment_count THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Course ' || :OLD.course_code ||
                ' has ' || v_enrollment_count ||
                ' active enrollments'
            );
        END IF;
    END IF;
END;
/

SHOW ERRORS TRIGGER trg_courses_protect;


-- ============================================================
-- PHASE 2: VERIFY TRIGGER OBJECTS
-- ============================================================

SELECT
    trigger_name,
    table_name,
    triggering_event,
    trigger_type,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY trigger_name;


-- Check compilation errors
SELECT
    name,
    type,
    line,
    position,
    text
FROM user_errors
WHERE name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT'
)
ORDER BY name, sequence;

-- ============================================================
-- END OF PHASE 2
-- ============================================================
