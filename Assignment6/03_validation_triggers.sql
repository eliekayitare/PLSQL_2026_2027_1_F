-- ===========================================
-- FILE: 03_validation_triggers.sql (Phase 2)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : Clean names/email, default status, reject bad email/status
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at NUMBER;
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));
    :NEW.status     := TRIM(:NEW.status);

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    ELSIF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'Invalid status: ' || :NEW.status);
    END IF;

    IF :NEW.email IS NOT NULL THEN
        v_at := INSTR(:NEW.email, '@');
        IF v_at < 2 OR INSTR(:NEW.email, '.', v_at) <= v_at + 1 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'Invalid e-mail: ' || :NEW.email);
        END IF;
    END IF;
END trg_students_validate;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : Default date/status; check student status and 500-level GPA
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    c_active  CONSTANT VARCHAR2(20) := 'Active';
    c_min_gpa CONSTANT NUMBER       := 3.0;
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
    v_found   BOOLEAN := FALSE;
BEGIN
    -- R2: defaults
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_enroll_active;
    END IF;

    -- Look up student and course (unknown ids are left to the foreign keys)
    BEGIN
        SELECT status, gpa INTO v_status, v_gpa
        FROM   students WHERE student_id = :NEW.student_id;
        SELECT course_code INTO v_code
        FROM   courses  WHERE course_id  = :NEW.course_id;
        v_found := TRUE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;
    END;

    IF v_found THEN
        -- R3
        IF NVL(v_status, '~') <> c_active THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                'Student ' || :NEW.student_id || ' has status ' || NVL(v_status, 'NULL'));
        END IF;
        -- R11: course code with a 5 as first digit, e.g. CS501
        IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = '5'
           AND NVL(v_gpa, 0) < c_min_gpa THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                'Student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'NULL')
                || ' for ' || v_code);
        END IF;
    END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : Validate/round score, derive grade, block direct grade changes
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
    -- R6: grade touched without the score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'Enrollment ' || :OLD.enrollment_id || ': change the score, not the grade');
    END IF;

    -- R5: range check, rounding, derived grade
    IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
            'Score ' || :NEW.score || ' is outside 0 to 100');
    END IF;

    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : Block deleting used courses and shrinking below active seats
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_cnt NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*) INTO v_cnt
        FROM   enrollments WHERE course_id = :OLD.course_id;
        IF v_cnt > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' still has ' || v_cnt || ' enrollment(s)');
        END IF;
    ELSIF UPDATING AND :NEW.max_students IS NOT NULL THEN
        SELECT COUNT(*) INTO v_cnt
        FROM   enrollments
        WHERE  course_id = :OLD.course_id
        AND    status    = reg_constants_pkg.c_enroll_active;
        IF :NEW.max_students < v_cnt THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code || ' has ' || v_cnt || ' active enrollments, new max is '
                || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/
SHOW ERRORS