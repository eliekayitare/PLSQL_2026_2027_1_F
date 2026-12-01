-- ============================================================================
-- SCRIPT: 03_validation_triggers.sql
-- PHASE : Phase 2 - Row-Level Validation Triggers (BEFORE)
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- Cleans the names and the e-mail, gives a missing status the value Active, rejects an invalid e-mail or status.
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    -- clean the values first, then validate the cleaned values
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- the e-mail must contain '@' and a '.' after it
    IF :NEW.email IS NOT NULL
       AND (INSTR(:NEW.email, '@') = 0
            OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'e-mail ' || :NEW.email);
    END IF;

    IF :NEW.status NOT IN (reg_constants_pkg.c_status_active, 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'status ' || :NEW.status);
    END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- Fills the missing date and status, then checks the student (R3) and the 500-level GPA rule (R11).
-- It reads STUDENTS and COURSES, never ENROLLMENTS, so there is no mutating-table error.
-- Unknown students and courses are left to the foreign keys.
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_status_active;
    END IF;

    -- MAX() returns NULL instead of NO_DATA_FOUND when the student or the course does not exist
    SELECT MAX(status), MAX(gpa)
      INTO v_status, v_gpa
      FROM students
     WHERE student_id = :NEW.student_id;

    SELECT MAX(course_code)
      INTO v_code
      FROM courses
     WHERE course_id = :NEW.course_id;

    IF v_status IS NOT NULL AND v_status <> reg_constants_pkg.c_status_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    IF v_code IS NOT NULL
       AND TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) >= reg_constants_pkg.c_level_advanced
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    v_code || ' needs a GPA of at least '
                                    || reg_constants_pkg.c_min_gpa_advanced
                                    || ', student ' || :NEW.student_id || ' has '
                                    || NVL(TO_CHAR(v_gpa), 'none'));
    END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- Rejects a grade change without a score change, rejects a score outside 0-100, rounds the score and always sets the grade.
-- FOLLOWS makes the firing order fixed: it runs after trg_enrollments_before_insert.
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'enrollment ' || :OLD.enrollment_id);
    END IF;

    IF :NEW.score IS NOT NULL THEN
        IF :NEW.score < reg_constants_pkg.c_score_min
           OR :NEW.score > reg_constants_pkg.c_score_max THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                        'score ' || :NEW.score);
        END IF;
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
    END IF;

    -- the grade is always derived from the score (NULL when the score is NULL)
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- DELETING: a course with any enrollment cannot be deleted (clear message instead of ORA-02292).
-- UPDATING: max_students cannot go below the number of Active enrollments.
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
          INTO v_count
          FROM enrollments
         WHERE course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :OLD.course_code || ' still has ' || v_count
                                        || ' enrollment(s)');
        END IF;
    ELSIF UPDATING THEN
        SELECT COUNT(*)
          INTO v_count
          FROM enrollments
         WHERE course_id = :OLD.course_id
           AND status = reg_constants_pkg.c_status_active;

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :OLD.course_code || ' has ' || v_count
                                        || ' Active enrollments, new capacity is '
                                        || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/

-- Check: all four triggers must be ENABLED and VALID
SELECT t.trigger_name, t.table_name, t.status AS trigger_status, o.status AS object_status
  FROM user_triggers t
  JOIN user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
 WHERE t.trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                          'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
 ORDER BY t.trigger_name;