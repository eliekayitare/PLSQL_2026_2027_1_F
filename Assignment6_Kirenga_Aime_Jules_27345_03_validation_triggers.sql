-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    -- Clean first and last names
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- Convert email to lowercase
    :NEW.email := LOWER(TRIM(:NEW.email));

    -- Validate email address
    IF :NEW.email IS NULL
       OR INSTR(:NEW.email, '@') = 0
       OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email address'
        );
    END IF;

    -- Set default student status
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Validate student status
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


DESC STUDENTS;

SELECT *
FROM STUDENTS
FETCH FIRST 5 ROWS ONLY;


-- ===========================================
-- TEST: Student Data Normalization
-- Trigger: trg_students_validate
-- Author: Kirenga Aime Jules | ID: 27345
-- ===========================================

SET SERVEROUTPUT ON;

UPDATE students
SET first_name = '  aLiCe  ',
    last_name  = ' jOHNSON ',
    email      = ' ALICE.TEST@EXAMPLE.COM ',
    status     = NULL
WHERE student_id = 1001;

SELECT student_id,
       first_name,
       last_name,
       email,
       status
FROM students
WHERE student_id = 1001;

ROLLBACK;


DESC ENROLLMENTS;

DESC COURSES;


-- ===========================================
-- Author: Kirenga Aime Jules | ID: 27345
-- TRIGGER: trg_enrollments_before_insert
-- Purpose: Validate enrollment before insertion
-- Rules: R2, R3, R11
-- ===========================================

CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
    -- Rule R2: Set default enrollment date and status
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Retrieve student and course information
    SELECT s.status, s.gpa, c.course_code
    INTO v_student_status, v_student_gpa, v_course_code
    FROM students s
    CROSS JOIN courses c
    WHERE s.student_id = :NEW.student_id
      AND c.course_id = :NEW.course_id;

    -- Reject students who are not Active
    IF UPPER(TRIM(v_student_status)) <> 'ACTIVE' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ID: ' || :NEW.student_id
        );
    END IF;

    -- Rule R11: Check GPA for 500-level courses
    IF SUBSTR(v_course_code, 1, 1) = '5'
       AND NVL(v_student_gpa, 0) < 3.0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student GPA is below 3.0 for course ' || v_course_code
        );
    END IF;
END;
/


-- ===========================================
-- Author: Kirenga Aime Jules | ID: 27345
-- TRIGGER: trg_enrollments_score
-- Purpose: Validate score and calculate grade
-- Rules: R5, R6
-- ===========================================

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade
ON enrollments
FOR EACH ROW
BEGIN
    -- Reject grade changes without score changes
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Grade cannot be changed without changing the score'
        );
    END IF;

    -- Validate score range
    IF :NEW.score < 0 OR :NEW.score > 100 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_score,
            'Score must be between 0 and 100'
        );
    END IF;

    -- Calculate score and grade
    IF INSERTING OR UPDATING('SCORE') THEN
        :NEW.score := reg_util_pkg.round_score(:NEW.score);
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END;
/


SELECT status, COUNT(*) AS total
FROM enrollments
GROUP BY status
ORDER BY status;

SELECT course_id, course_code, max_students
FROM courses
FETCH FIRST 10 ROWS ONLY;


-- ===========================================
-- Author: Kirenga Aime Jules | ID: 27345
-- TRIGGER: trg_courses_protect
-- Purpose: Protect courses with enrollments
-- Rules: R9
-- ===========================================

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students
ON courses
FOR EACH ROW
DECLARE
    v_enrollment_count NUMBER;
BEGIN
    -- Reject deletion of a course with enrollments
    IF DELETING THEN
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_enrollment_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course ' || :OLD.course_code ||
                ' has existing enrollments'
            );
        END IF;

    -- Reject capacity below active enrollments
    ELSIF UPDATING('MAX_STUDENTS') THEN
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id
          AND UPPER(TRIM(status)) = 'ACTIVE';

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
