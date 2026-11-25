
-- ============================================
-- Trigger: TRG_STUDENTS_VALIDATE
-- Purpose: Validates and formats student data.
-- Table: STUDENTS
-- Timing: BEFORE
-- Level: ROW
-- Events: INSERT OR UPDATE
-- Rule: R1
-- Author: SHEJA SANDRA
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at_position  NUMBER;
    v_dot_position NUMBER;
BEGIN
    -- Clean and format student names
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- Check that names are not empty
    IF :NEW.first_name IS NULL OR :NEW.last_name IS NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'First name and last name are required'
        );
    END IF;

    -- Set default status and format it
    :NEW.status := INITCAP(NVL(TRIM(:NEW.status), 'Active'));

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

    -- Convert email to lowercase
    IF :NEW.email IS NULL THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Email is required'
        );
    END IF;

    :NEW.email := LOWER(:NEW.email);

    -- Find the positions of @ and the dot after it
    v_at_position := INSTR(:NEW.email, '@');

    IF v_at_position > 0 THEN
        v_dot_position := INSTR(
            :NEW.email,
            '.',
            v_at_position + 1
        );
    ELSE
        v_dot_position := 0;
    END IF;

    -- Validate email format
    IF v_at_position <= 1 OR v_dot_position = 0
       OR v_dot_position = LENGTH(:NEW.email) THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email address'
        );
    END IF;

END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_STUDENTS_VALIDATE';

SET SERVEROUTPUT ON;

DECLARE
    v_name   students.first_name%TYPE;
    v_last   students.last_name%TYPE;
    v_email  students.email%TYPE;
    v_status students.status%TYPE;
BEGIN
    INSERT INTO students (
        student_id,
        first_name,
        last_name,
        email
    )
    VALUES (
        99999,
        '   jane ',
        ' DOE',
        'Jane.Doe@Email.com'
    );

    SELECT first_name, last_name, email, status
    INTO v_name, v_last, v_email, v_status
    FROM students
    WHERE student_id = 99999;

    DBMS_OUTPUT.PUT_LINE('First name: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Last name: ' || v_last);
    DBMS_OUTPUT.PUT_LINE('Email: ' || v_email);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);

    ROLLBACK;
END;
/

DESC students;
DESC courses;


-- ============================================
-- Trigger: TRG_ENROLLMENTS_BEFORE_INSERT
-- Purpose: Sets enrollment defaults and checks
--          student eligibility.
-- Table: ENROLLMENTS
-- Timing: BEFORE
-- Level: ROW
-- Events: INSERT
-- Rules: R2, R3, R11
-- Author: SHEJA SANDRA
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
BEGIN
    -- R2: Set default enrollment date and status
    :NEW.enrollment_date := NVL(:NEW.enrollment_date, SYSDATE);
    :NEW.status := NVL(TRIM(:NEW.status), 'Active');

    -- Get the student's status and GPA
    SELECT status, gpa
    INTO v_student_status, v_student_gpa
    FROM students
    WHERE student_id = :NEW.student_id;

    -- R3: Only active students may enroll
    IF NVL(v_student_status, 'Inactive') <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Only active students may enroll'
        );
    END IF;

    -- Get the course code
    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = :NEW.course_id;

    -- R11: 500-level courses require GPA >= 3.0
    IF REGEXP_LIKE(v_course_code, '^[A-Z]+5[0-9]{2}$')
       AND NVL(v_student_gpa, 0) < 3.0 THEN

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'A GPA of at least 3.0 is required for 500-level courses'
        );
    END IF;

END;
/

SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_BEFORE_INSERT';

SELECT student_id, first_name, status
FROM students
WHERE student_id = 1010;

SELECT course_id, course_code
FROM courses
WHERE course_id = 103;


SET SERVEROUTPUT ON;

DECLARE
    v_enrollment_id NUMBER;
    v_date          DATE;
    v_status        VARCHAR2(20);
BEGIN
    -- Generate a temporary enrollment ID
    SELECT NVL(MAX(enrollment_id), 0) + 1
    INTO v_enrollment_id
    FROM enrollments;

    -- Insert without enrollment_date or status
    INSERT INTO enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    VALUES (
        v_enrollment_id,
        1010,
        103
    );

    -- Check the values supplied by the trigger
    SELECT enrollment_date, status
    INTO v_date, v_status
    FROM enrollments
    WHERE enrollment_id = v_enrollment_id;

    DBMS_OUTPUT.PUT_LINE('Enrollment date: ' ||
        TO_CHAR(v_date, 'DD-MON-YYYY'));

    DBMS_OUTPUT.PUT_LINE('Enrollment status: ' || v_status);

    IF TRUNC(v_date) = TRUNC(SYSDATE)
       AND v_status = 'Active' THEN
        DBMS_OUTPUT.PUT_LINE('PASS: R2 works correctly');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL: R2 did not work correctly');
    END IF;

    ROLLBACK;
END;
/

SELECT student_id, first_name, status
FROM students
WHERE student_id = 1049;


SET SERVEROUTPUT ON;

DECLARE
    v_enrollment_id NUMBER;
BEGIN
    -- Temporarily suspend student 1049
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    -- Generate a temporary enrollment ID
    SELECT NVL(MAX(enrollment_id), 0) + 1
    INTO v_enrollment_id
    FROM enrollments;

    -- Try to enroll the suspended student
    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            v_enrollment_id,
            1049,
            105
        );

        DBMS_OUTPUT.PUT_LINE('FAIL: Suspended student was allowed to enroll');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('PASS: R3 - Inactive student enrollment rejected');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
            END IF;
    END;

    ROLLBACK;
END;
/

SELECT student_id, first_name, gpa, status
FROM students
WHERE student_id = 1016;

SELECT course_id, course_code
FROM courses
WHERE course_id = 110;


SET SERVEROUTPUT ON;

DECLARE
    v_enrollment_id NUMBER;
BEGIN
    SELECT NVL(MAX(enrollment_id), 0) + 1
    INTO v_enrollment_id
    FROM enrollments;

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            v_enrollment_id,
            1016,
            110
        );

        DBMS_OUTPUT.PUT_LINE('FAIL: Student with GPA below 3.0 was allowed');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('PASS: R11 - Low GPA enrollment rejected');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error: ' || SQLERRM);
            END IF;
    END;

    ROLLBACK;
END;
/

-- ============================================
-- Trigger: TRG_ENROLLMENTS_SCORE
-- Purpose: Validates scores and calculates grades.
-- Table: ENROLLMENTS
-- Timing: BEFORE
-- Level: ROW
-- Events: INSERT OR UPDATE OF SCORE, GRADE
-- Rules: R5, R6
-- Author: SHEJA SANDRA
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade
ON enrollments
FOR EACH ROW
BEGIN
    -- R6: Prevent changing grade without changing score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Change the score to update the grade'
        );
    END IF;

    -- R5: Allow NULL score and NULL grade
    IF :NEW.score IS NULL THEN
        :NEW.grade := NULL;
    ELSE
        -- Validate score range
        IF :NEW.score < 0 OR :NEW.score > 100 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100'
            );
        END IF;

        -- Round score to nearest 0.5
        :NEW.score := reg_util_pkg.round_score(:NEW.score);

        -- Calculate grade automatically
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    END IF;
END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_SCORE';

SELECT enrollment_id, student_id, course_id, score, grade
FROM enrollments
WHERE enrollment_id = 5;

SET SERVEROUTPUT ON;

DECLARE
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
BEGIN
    UPDATE enrollments
    SET score = 87.3
    WHERE enrollment_id = 5;

    SELECT score, grade
    INTO v_score, v_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
    DBMS_OUTPUT.PUT_LINE('Calculated grade: ' || v_grade);

    IF v_score = 87.5 AND v_grade = 'B' THEN
        DBMS_OUTPUT.PUT_LINE('PASS: R5 works correctly');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL: R5 needs checking');
    END IF;

    ROLLBACK;
END;
/
SET SERVEROUTPUT ON;

BEGIN
    UPDATE enrollments
    SET score = 105
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('FAIL: Invalid score was accepted');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
            DBMS_OUTPUT.PUT_LINE('PASS: Invalid score rejected');
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error ' || SQLERRM);
        END IF;
END;
/

SET SERVEROUTPUT ON;

BEGIN
    UPDATE enrollments
    SET grade = 'A'
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('FAIL: Grade-only change was accepted');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
            DBMS_OUTPUT.PUT_LINE('PASS: Grade-only change rejected');
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error ' || SQLERRM);
        END IF;
END;
/


-- ============================================
-- Trigger: trg_courses_protect
-- Purpose: Prevent deletion of courses with enrollments
--          and prevent capacity below active enrollments
-- Table: COURSES
-- Timing: BEFORE
-- Level: ROW
-- Events: DELETE OR UPDATE OF max_students
-- Rules: R9
-- Author: Sheja Sandra
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_enrollment_count NUMBER;
BEGIN
    IF DELETING THEN

        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_enrollment_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course cannot be deleted because it has enrollments'
            );
        END IF;

    ELSIF UPDATING('MAX_STUDENTS') THEN

        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id
          AND status = 'Active';

        IF :NEW.max_students < v_enrollment_count THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Maximum students cannot be below active enrollments'
            );
        END IF;

    END IF;
END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_COURSES_PROTECT';

SET SERVEROUTPUT ON;

BEGIN
    DELETE FROM courses
    WHERE course_id = 101;

    DBMS_OUTPUT.PUT_LINE('FAIL: Course deletion was allowed');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
            DBMS_OUTPUT.PUT_LINE('PASS: Course with enrollments protected');
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error ' || SQLERRM);
        END IF;
END;
/

SET SERVEROUTPUT ON;

BEGIN
    UPDATE courses
    SET max_students = 2
    WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('FAIL: Capacity was reduced below active enrollments');

EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
            DBMS_OUTPUT.PUT_LINE('PASS: Capacity protection works');
            DBMS_OUTPUT.PUT_LINE('Error: ' || SQLCODE);
        ELSE
            DBMS_OUTPUT.PUT_LINE('FAIL: Unexpected error ' || SQLERRM);
        END IF;
END;
/