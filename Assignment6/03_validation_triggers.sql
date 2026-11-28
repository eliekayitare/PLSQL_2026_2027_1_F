SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : cleans names and e-mail, gives a missing status the value
--           'Active', rejects an invalid e-mail or status
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at NUMBER;
BEGIN
    -- Clean the values first
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));
    :NEW.status     := NVL(TRIM(:NEW.status), reg_constants_pkg.c_student_active);

    -- The e-mail needs an '@' and a '.' somewhere after it
    -- (a missing e-mail is left alone, the column allows NULL)
    IF :NEW.email IS NOT NULL THEN
        v_at := INSTR(:NEW.email, '@');
        IF v_at = 0 OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'e-mail ' || :NEW.email || ' is not valid');
        END IF;
    END IF;

    -- The status must be one of the four allowed values
    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'status ' || :NEW.status || ' is not allowed');
    END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : fills the date and status when missing, then checks that the
--           student is Active and that a 500-level course gets a student
--           with a high enough GPA
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_gpa            students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
    -- R2: defaults
    :NEW.enrollment_date := NVL(:NEW.enrollment_date, SYSDATE);
    :NEW.status          := NVL(:NEW.status, reg_constants_pkg.c_enrollment_active);

    -- MAX() gives NULL instead of an error when the student or course does not
    -- exist: the foreign keys reject those rows, so they are not checked here
    SELECT MAX(status), MAX(gpa)
    INTO   v_student_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;

    SELECT MAX(course_code)
    INTO   v_course_code
    FROM   courses
    WHERE  course_id = :NEW.course_id;

    -- R3: only Active students may be enrolled
    IF v_student_status IS NOT NULL
       AND v_student_status <> reg_constants_pkg.c_student_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'student ' || :NEW.student_id || ' is ' || v_student_status);
    END IF;

    -- R11: the first digit of the code is the level (CS501 -> 5)
    IF TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]')) = reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'student ' || :NEW.student_id || ' has GPA '
                                    || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none') || ', '
                                    || v_course_code || ' needs '
                                    || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.0'));
    END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : keeps score and grade correct: checks the range, rounds the
--           score, derives the grade, and refuses a grade changed alone
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: on an UPDATE, the grade may not change unless the score is in the statement
    IF UPDATING('GRADE')
       AND NOT UPDATING('SCORE')
       AND NVL(:NEW.grade, '-') <> NVL(:OLD.grade, '-') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'enrollment ' || :OLD.enrollment_id
                                    || ': grade ' || NVL(:OLD.grade, '-')
                                    || ' -> ' || NVL(:NEW.grade, '-'));
    END IF;

    -- R5: the score must be between 0 and 100
    IF :NEW.score IS NOT NULL
       AND (:NEW.score < reg_constants_pkg.c_min_score
            OR :NEW.score > reg_constants_pkg.c_max_score) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'score ' || :NEW.score || ' must be between '
                                    || reg_constants_pkg.c_min_score || ' and '
                                    || reg_constants_pkg.c_max_score);
    END IF;

    -- R5: round the score, then the grade always comes from the score
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : stops the deletion of a course that has enrollments, and stops
--           max_students from going below the Active enrollments
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :OLD.course_code || ' still has '
                                        || v_count || ' enrollment(s)');
        END IF;

    ELSIF UPDATING THEN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id
        AND    status    = reg_constants_pkg.c_enrollment_active;

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :OLD.course_code || ' has ' || v_count
                                        || ' Active enrollments, new capacity is '
                                        || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/

-- Check that the four triggers compiled and are enabled
SELECT trigger_name, table_name, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER  BY trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type = 'TRIGGER'
AND    object_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                       'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER  BY object_name;