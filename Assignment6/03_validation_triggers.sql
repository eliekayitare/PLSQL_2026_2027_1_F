-- ==============================================================================
--  FILE    : 03_validation_triggers.sql
--  PHASE   : Phase 2 - Row-Level Validation Triggers (BEFORE)
--  AUTHOR  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================

SET SERVEROUTPUT ON;

-- ==============================================================================
--  TRIGGER : trg_students_validate
--  Table   : STUDENTS
--  Timing  : BEFORE | Level: ROW
--  Events  : INSERT OR UPDATE
--  Rules   : R1
--  Purpose : Normalizes student names and email, defaults status to Active,
--            and rejects invalid emails or statuses.
--  Author  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_pos  PLS_INTEGER;
    v_dot_pos PLS_INTEGER;
BEGIN
    -- Normalize first and last names (trimmed proper case)
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- Normalize email to trimmed lowercase and validate '@' followed by '.'
    :NEW.email := LOWER(TRIM(:NEW.email));
    v_at_pos   := INSTR(:NEW.email, '@');
    v_dot_pos  := INSTR(:NEW.email, '.', v_at_pos + 1);

    IF :NEW.email IS NULL
       OR v_at_pos <= 1
       OR v_dot_pos <= v_at_pos + 1
       OR INSTR(:NEW.email, '.', -1) = LENGTH(:NEW.email) THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid e-mail address: ' || NVL(:NEW.email, 'NULL')
        );
    END IF;

    -- Default missing status to 'Active' and validate allowed values
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid status: ' || :NEW.status
        );
    END IF;
END trg_students_validate;
/

-- ==============================================================================
--  TRIGGER : trg_enrollments_before_insert
--  Table   : ENROLLMENTS
--  Timing  : BEFORE | Level: ROW
--  Events  : INSERT
--  Rules   : R2, R3, R11
--  Purpose : Supplies default enrollment_date and status, and verifies student
--            is Active and meets the 3.0 GPA requirement for 500-level courses.
--  Author  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_stu_status  students.status%TYPE;
    v_stu_gpa     students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    -- R2: Default missing enrollment_date and status
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Look up student and course attributes (let FK constraints handle missing IDs)
    BEGIN
        SELECT status, gpa
        INTO v_stu_status, v_stu_gpa
        FROM students
        WHERE student_id = :NEW.student_id;

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    -- R3: Only Active students may be enrolled
    IF v_stu_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' has status ' || v_stu_status
        );
    END IF;

    -- R11: 500-level courses require GPA >= 3.0
    IF REGEXP_LIKE(UPPER(TRIM(v_course_code)), '^[A-Z]+5[0-9]{2}$')
       AND NVL(v_stu_gpa, 0) < 3.0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            v_course_code || ' requires GPA >= 3.0 (student ' ||
            :NEW.student_id || ' has ' || NVL(TO_CHAR(v_stu_gpa), 'NULL') || ')'
        );
    END IF;
END trg_enrollments_before_insert;
/

-- ==============================================================================
--  TRIGGER : trg_enrollments_score
--  Table   : ENROLLMENTS
--  Timing  : BEFORE | Level: ROW
--  Events  : INSERT OR UPDATE OF score, grade
--  Rules   : R5, R6
--  Purpose : Prevents standalone grade edits, validates 0..100 score range,
--            rounds score to nearest 0.5, and derives letter grade.
--  Author  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: Block updates that change grade without updating score
    IF UPDATING AND UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Grade cannot be updated directly without changing score'
        );
    END IF;

    -- R6: Block inserts that supply a grade while score is NULL
    IF INSERTING AND :NEW.score IS NULL AND :NEW.grade IS NOT NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Grade cannot be set when score is NULL'
        );
    END IF;

    -- R5: Validate score range, round to 0.5, and derive grade
    IF :NEW.score IS NOT NULL THEN
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || :NEW.score || ' must be between 0 and 100'
            );
        END IF;

        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        :NEW.grade := NULL;
    END IF;
END trg_enrollments_score;
/

-- ==============================================================================
--  TRIGGER : trg_courses_protect
--  Table   : COURSES
--  Timing  : BEFORE | Level: ROW
--  Events  : DELETE OR UPDATE OF max_students
--  Rules   : R9
--  Purpose : Blocks deleting courses with enrollments and prevents lowering
--            max_students below current Active enrollment count.
--  Author  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================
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
          AND status = 'Active';

        IF :NEW.max_students IS NULL OR :NEW.max_students < v_active_enrollments THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' has ' || v_active_enrollments ||
                ' Active enrollment(s); cannot reduce max_students to ' ||
                NVL(TO_CHAR(:NEW.max_students), 'NULL')
            );
        END IF;
    END IF;
END trg_courses_protect;
/