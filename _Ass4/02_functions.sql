-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
--            90 - 100 : A
--            80 - <90 : B
--            70 - <80 : C
--            60 - <70 : D
--             0 - <60 : F
-- Rules   : R6
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

--1.1
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
)
RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    ELSIF p_score >= 90 AND p_score <= 100 THEN
        RETURN 'A';
    ELSIF p_score >= 80 THEN
        RETURN 'B';
    ELSIF p_score >= 70 THEN
        RETURN 'C';
    ELSIF p_score >= 60 THEN
        RETURN 'D';
    ELSE
        RETURN 'F';
    END IF;
END;
/
-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : Returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (full name or Unknown student)
-- Rules   : None
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_full_name VARCHAR2(200);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_full_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_full_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/
-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : Calculates available seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (remaining seats or NULL)
-- Rules   : R3
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_seats NUMBER;
BEGIN
    SELECT c.max_students -
           COUNT(CASE WHEN e.status = 'Active' THEN 1 END)
    INTO v_seats
    FROM courses c
    LEFT JOIN enrollments e
        ON c.course_id = e.course_id
    WHERE c.course_id = p_course_id
    GROUP BY c.max_students;

    RETURN v_seats;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : Calculates the average of graded student scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (average rounded to 2 decimal places)
--           NULL when no scores are graded
-- Rules   : R7
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_average;
END;
/
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : Calculates the average of graded student scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (average rounded to 2 decimal places)
--           NULL when no scores are graded
-- Rules   : R7
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_average;
END;
/
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : Calculates the average of graded student scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (average rounded to 2 decimal places)
--           NULL when no scores are graded
-- Rules   : R7
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_average;
END;
/
-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : Checks whether a student can enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 (OK or first failed rule)
-- Rules   : R1, R2, R3, R4
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count NUMBER;
BEGIN

    -- Check 1: Student exists
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- Check 2: Student is Active
    IF v_status <> 'Active' OR v_status IS NULL THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check 3: Course exists
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check 4: Already enrolled
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Check 5: Course is full
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check 6: 500-level course requires GPA 3.0
    IF SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1) = '5'
       AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    -- All conditions passed
    RETURN 'OK';

END;
/
