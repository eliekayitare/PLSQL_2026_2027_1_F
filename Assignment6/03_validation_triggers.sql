SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 60

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_pos PLS_INTEGER;
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));
    :NEW.status     := INITCAP(TRIM(NVL(:NEW.status, 'Active')));

    IF :NEW.email IS NOT NULL THEN
        v_at_pos := INSTR(:NEW.email, '@');
        IF v_at_pos = 0
           OR INSTR(:NEW.email, '.', v_at_pos + 1) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'invalid e-mail ' || :NEW.email);
        END IF;
    END IF;

    IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'invalid status ' || :NEW.status);
    END IF;
END trg_students_validate;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    c_min_gpa     CONSTANT NUMBER := 3.0;
    c_level_first CONSTANT NUMBER := 500;
    c_level_last  CONSTANT NUMBER := 599;
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_code        courses.course_code%TYPE;
BEGIN
    :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
    :NEW.status          := NVL(:NEW.status, 'Active');

    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = :NEW.student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'student ' || :NEW.student_id || ' does not exist');
    END;

    SELECT MAX(course_code)
    INTO   v_code
    FROM   courses
    WHERE  course_id = :NEW.course_id;

    IF v_status <> 'Active' THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) BETWEEN c_level_first AND c_level_last
       AND NVL(v_gpa, 0) < c_min_gpa THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'GPA ' || NVL(TO_CHAR(v_gpa), 'unknown')
                                    || ' is below ' || TO_CHAR(c_min_gpa, 'FM0.0')
                                    || ' for ' || v_code);
    END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    IF UPDATING('GRADE')
       AND ( NOT UPDATING('SCORE')
             OR ( NVL(:NEW.score, -1)    = NVL(:OLD.score, -1)
              AND NVL(:NEW.grade, '~')  <> NVL(:OLD.grade, '~') ) ) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'enrollment ' || :OLD.enrollment_id
                                    || ' grade can only follow the score');
    END IF;

    IF :NEW.score IS NOT NULL AND :NEW.score NOT BETWEEN 0 AND 100 THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'score ' || :NEW.score || ' is not between 0 and 100');
    END IF;

    IF INSERTING OR UPDATING('SCORE') OR UPDATING('GRADE') THEN
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END trg_enrollments_score;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_enrollments PLS_INTEGER;
    v_active      PLS_INTEGER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO   v_enrollments
        FROM   enrollments
        WHERE  course_id = :OLD.course_id;

        IF v_enrollments > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :OLD.course_code || ' still has '
                                        || v_enrollments || ' enrollment(s)');
        END IF;
    ELSIF UPDATING THEN
        SELECT COUNT(*)
        INTO   v_active
        FROM   enrollments
        WHERE  course_id = :OLD.course_id
        AND    status    = 'Active';

        IF :NEW.max_students < v_active THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :OLD.course_code || ' has ' || v_active
                                        || ' Active enrollments, new capacity '
                                        || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/
SHOW ERRORS

COLUMN trigger_name FORMAT A32
COLUMN table_name   FORMAT A12
COLUMN trigger_type FORMAT A16
COLUMN triggering_event FORMAT A32
COLUMN object_name  FORMAT A32

SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type = 'TRIGGER'
ORDER  BY object_name;
