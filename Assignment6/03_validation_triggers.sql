-- ============================================================================
-- FILE: 03_validation_triggers.sql
-- Purpose: BEFORE row-level validation triggers on STUDENTS, ENROLLMENTS,
--          and COURSES (R1, R2, R3, R5, R6, R9, R11).
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

-- TRIGGER: trg_students_validate
-- Table  : STUDENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE
-- Rules  : R1
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_pos  PLS_INTEGER;
    v_dot_pos PLS_INTEGER;
BEGIN
    IF :NEW.first_name IS NOT NULL THEN
        :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    END IF;

    IF :NEW.last_name IS NOT NULL THEN
        :NEW.last_name := INITCAP(TRIM(:NEW.last_name));
    END IF;

    IF :NEW.email IS NOT NULL THEN
        :NEW.email := LOWER(TRIM(:NEW.email));
        v_at_pos  := INSTR(:NEW.email, '@');
        v_dot_pos := INSTR(:NEW.email, '.', v_at_pos + 1);
        IF v_at_pos = 0 OR v_dot_pos = 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_student,
                'Invalid email format: ' || :NEW.email
            );
        END IF;
    ELSE
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Email cannot be NULL'
        );
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status: ' || :NEW.status
        );
    END IF;
END trg_students_validate;
/

-- TRIGGER: trg_enrollments_before_insert
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT
-- Rules  : R2, R3, R11
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_stu_status  students.status%TYPE;
    v_stu_gpa     students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    SELECT status, gpa
      INTO v_stu_status, v_stu_gpa
      FROM students
     WHERE student_id = :NEW.student_id;

    IF v_stu_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id || ' status is ' || v_stu_status
        );
    END IF;

    SELECT course_code
      INTO v_course_code
      FROM courses
     WHERE course_id = :NEW.course_id;

    IF REGEXP_LIKE(v_course_code, '^[A-Za-z]+5[0-9]{2}') THEN
        IF NVL(v_stu_gpa, 0) < 3.0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_gpa_too_low,
                'Student ' || :NEW.student_id || ' GPA ' || NVL(TO_CHAR(v_stu_gpa), 'NULL')
                || ' is below 3.0 for ' || v_course_code
            );
        END IF;
    END IF;
END trg_enrollments_before_insert;
/

-- TRIGGER: trg_enrollments_score
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules  : R5, R6
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Enrollment ' || :NEW.enrollment_id
        );
    END IF;

    IF INSERTING OR UPDATING('SCORE') THEN
        IF :NEW.score IS NULL THEN
            :NEW.grade := NULL;
        ELSE
            IF :NEW.score < 0 OR :NEW.score > 100 THEN
                trg_support_pkg.raise_error(
                    trg_support_pkg.c_err_invalid_score,
                    'Score ' || :NEW.score || ' out of range [0..100]'
                );
            END IF;
            :NEW.score := reg_util_pkg.round_score(:NEW.score);
            :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
        END IF;
    END IF;
END trg_enrollments_score;
/

-- TRIGGER: trg_courses_protect
-- Table  : COURSES
-- Timing : BEFORE  Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules  : R9
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_total_enr  NUMBER;
    v_active_enr NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
          INTO v_total_enr
          FROM enrollments
         WHERE course_id = :OLD.course_id;

        IF v_total_enr > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' has ' || v_total_enr || ' enrollment(s)'
            );
        END IF;
    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
          INTO v_active_enr
          FROM enrollments
         WHERE course_id = :OLD.course_id
           AND status = 'Active';

        IF :NEW.max_students < v_active_enr THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' has ' || v_active_enr || ' Active enrollment(s)'
            );
        END IF;
    END IF;
END trg_courses_protect;
/