-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 03_validation_triggers.sql
-- Phase   : 2 - Row-level validation triggers (BEFORE)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_pos NUMBER;
BEGIN
    -- R1: clean the names and the e-mail
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    -- R1: the e-mail must contain '@' and a '.' after it (a missing
    -- e-mail is allowed: there is nothing to check)
    IF :NEW.email IS NOT NULL THEN
        v_at_pos := INSTR(:NEW.email, '@');
        IF v_at_pos = 0 OR INSTR(:NEW.email, '.', v_at_pos) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'Invalid e-mail: ' || :NEW.email);
        END IF;
    END IF;

    -- R1: a missing status becomes Active, any other value must be valid
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_student_active;
    END IF;

    IF :NEW.status NOT IN (reg_constants_pkg.c_student_active,
                           trg_support_pkg.c_status_inactive,
                           trg_support_pkg.c_status_suspended,
                           trg_support_pkg.c_status_graduated) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'Invalid status: ' || :NEW.status);
    END IF;
END trg_students_validate;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_found       BOOLEAN := TRUE;
BEGIN
    -- R2: a missing date and a missing status get their default values
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_enrollment_active;
    END IF;

    -- Look up the student and the course (other tables, so no mutating
    -- table problem). The foreign keys reject unknown students and
    -- courses, so a missing row is simply ignored here.
    BEGIN
        SELECT s.status, s.gpa, c.course_code
        INTO   v_status, v_gpa, v_course_code
        FROM   students s
               CROSS JOIN courses c
        WHERE  s.student_id = :NEW.student_id
        AND    c.course_id  = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_found := FALSE;
    END;

    IF v_found THEN
        -- R3: only Active students may be enrolled
        IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                        'Student ' || :NEW.student_id || ' has status '
                                        || NVL(v_status, 'none'));
        END IF;

        -- R11: 500-level courses need the minimum GPA
        IF REGEXP_SUBSTR(v_course_code, '[0-9]') = reg_constants_pkg.c_level_500
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                        'Student ' || :NEW.student_id || ' has GPA '
                                        || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none')
                                        || ' for ' || v_course_code);
        END IF;
    END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
-- FOLLOWS makes the order fixed: for an INSERT, the checks of
-- trg_enrollments_before_insert run first, then this trigger.
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        -- R6: the grade cannot be changed on its own
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'Enrollment ' || :OLD.enrollment_id
                                    || ': change the score, the grade follows');

    ELSIF INSERTING OR UPDATING('SCORE') THEN
        -- R5: the score must be inside the valid range
        IF :NEW.score IS NOT NULL
           AND (:NEW.score < reg_constants_pkg.c_min_score
                OR :NEW.score > reg_constants_pkg.c_max_score) THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                        'Score ' || :NEW.score || ' is not between '
                                        || reg_constants_pkg.c_min_score || ' and '
                                        || reg_constants_pkg.c_max_score);
        END IF;

        -- R5, R6: round the score and always derive the grade from it
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END trg_enrollments_score;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    IF DELETING THEN
        -- R9: a course that still has enrollments cannot be deleted
        -- (a clear message instead of the foreign-key error ORA-02292)
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :OLD.course_code || ' still has ' || v_count
                                        || ' enrollment(s)');
        END IF;

    ELSIF UPDATING('MAX_STUDENTS') THEN
        -- R9: the new capacity cannot be below the Active enrollments
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id
        AND    status    = reg_constants_pkg.c_enrollment_active;

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :OLD.course_code || ' has ' || v_count
                                        || ' active enrollment(s), new capacity is '
                                        || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/
SHOW ERRORS
