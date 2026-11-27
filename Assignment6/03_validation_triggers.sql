-- ============================================================================
-- SCRIPT: 03_validation_triggers.sql
-- PHASE : Phase 2 - Row-level validation triggers (BEFORE)
-- ============================================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : cleans names and e-mail, gives a missing status 'Active',
--           rejects an invalid e-mail or status
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at NUMBER;
BEGIN
    -- clean the names and the e-mail
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));

    -- missing status becomes Active
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_student_active;
    END IF;

    -- e-mail must contain '@' and a '.' after it
    IF :NEW.email IS NOT NULL THEN
        v_at := INSTR(:NEW.email, '@');
        IF v_at = 0 OR INSTR(:NEW.email, '.', v_at) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'invalid e-mail ' || :NEW.email);
        END IF;
    END IF;

    -- status must be one of the four allowed values
    IF :NEW.status NOT IN (reg_constants_pkg.c_student_active,
                           trg_support_pkg.c_status_inactive,
                           trg_support_pkg.c_status_suspended,
                           trg_support_pkg.c_status_graduated) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'invalid status ' || :NEW.status);
    END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : fills a missing date and status, then rejects the insert
--           if the student is not Active or if the course is a
--           500-level course and the GPA is too low
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_level       NUMBER;
BEGIN
    -- R2: default date and status
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_enroll_active;
    END IF;

    -- look up the student and the course (other tables, so no mutating problem)
    -- an unknown student or course is left to the foreign keys
    BEGIN
        SELECT status, gpa
          INTO v_status, v_gpa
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

    -- R3: only Active students
    IF v_status <> reg_constants_pkg.c_student_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    -- R11: 500-level courses need a minimum GPA (CS501 -> 501 -> 500)
    v_level := TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+')), -2);

    IF v_level = reg_constants_pkg.c_restricted_level
       AND (v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_min_gpa_restricted) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    v_course_code || ' needs ' || TO_CHAR(reg_constants_pkg.c_min_gpa_restricted, 'FM0.0')
                                    || ', student ' || :NEW.student_id || ' has ' || NVL(TO_CHAR(v_gpa), 'no GPA'));
    END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : checks the score, rounds it to 0.5 and always derives
--           the grade from the score; a grade cannot be set alone
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: the grade can only change through the score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'enrollment ' || :OLD.enrollment_id || ', update the score instead');

    ELSIF INSERTING OR UPDATING('SCORE') THEN
        -- R5: score range
        IF :NEW.score < reg_constants_pkg.c_min_score
           OR :NEW.score > reg_constants_pkg.c_max_score THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                        :NEW.score || ' is not between ' || reg_constants_pkg.c_min_score
                                        || ' and ' || reg_constants_pkg.c_max_score);
        END IF;

        -- R5: round the score and derive the grade (NULL score gives NULL grade)
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : a course with enrollments cannot be deleted, and
--           max_students cannot go below the Active enrollments
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
-- Note: I count from ENROLLMENTS directly and do not call
-- reg_util_pkg.seats_left, because seats_left reads COURSES, which is the
-- table this trigger is on (that would give ORA-04091).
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
                                        :OLD.course_code || ' has ' || v_count || ' enrollment(s)');
        END IF;

    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
          INTO v_count
          FROM enrollments
         WHERE course_id = :NEW.course_id
           AND status = reg_constants_pkg.c_enroll_active;

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :NEW.course_code || ' has ' || v_count
                                        || ' Active enrollments, cannot set max_students to ' || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/

SELECT trigger_name, table_name, status
  FROM user_triggers
 WHERE trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
 ORDER BY trigger_name;
