-- ============================================================
-- Project : INSY 8311 - Assignment 4: Registrar Module
-- File    : 02_functions.sql
-- Phase   : 1 - Helper functions (none of them changes data)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET LINESIZE 200
SET PAGESIZE 100

-- ============================================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN enrollments.score%TYPE (NUMBER)
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- ============================================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN enrollments.score%TYPE
) RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    END IF;

    RETURN CASE
               WHEN p_score >= 90 THEN 'A'
               WHEN p_score >= 80 THEN 'B'
               WHEN p_score >= 70 THEN 'C'
               WHEN p_score >= 60 THEN 'D'
               ELSE 'F'
           END;
END fn_letter_grade;
/

-- ============================================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the
--           ID does not exist
-- ============================================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
    v_first_name students.first_name%TYPE;
    v_last_name  students.last_name%TYPE;
BEGIN
    SELECT first_name, last_name
    INTO   v_first_name, v_last_name
    FROM   students
    WHERE  student_id = p_student_id;

    RETURN v_first_name || ' ' || v_last_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/

-- ============================================================
-- FUNCTION: fn_seats_left
-- Purpose : number of free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students minus the number of Active
--           enrollments; NULL if the course does not exist
-- ============================================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
    c_active     CONSTANT enrollments.status%TYPE := 'Active';
    v_max        courses.max_students%TYPE;
    v_active_cnt NUMBER;
BEGIN
    SELECT max_students
    INTO   v_max
    FROM   courses
    WHERE  course_id = p_course_id;

    SELECT COUNT(*)
    INTO   v_active_cnt
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status = c_active;

    RETURN v_max - v_active_cnt;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/

-- ============================================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals; NULL if the student
--           has nothing graded (or does not exist)
-- ============================================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO   v_average
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    RETURN v_average;
END fn_student_average;
/

-- ============================================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK', or the FIRST rule that fails, checked
--           in this order: 'STUDENT NOT FOUND',
--           'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- ============================================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    c_active       CONSTANT students.status%TYPE := 'Active';
    c_advanced_lvl CONSTANT VARCHAR2(1) := '5';
    c_advanced_gpa CONSTANT NUMBER := 3.0;
    v_status       students.status%TYPE;
    v_gpa          students.gpa%TYPE;
    v_course_code  courses.course_code%TYPE;
    v_already      NUMBER;
    v_seats        NUMBER;
    v_level        VARCHAR2(1);
BEGIN
    -- Student must exist
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- R1: only Active students may enroll
    IF v_status IS NULL OR v_status <> c_active THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Course must exist
    BEGIN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- R2: no double enrollment
    SELECT COUNT(*)
    INTO   v_already
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_already > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3: the course must still have a free seat
    v_seats := fn_seats_left(p_course_id);
    IF v_seats IS NOT NULL AND v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- R4: 500-level courses (first digit of the code's number is 5) need GPA >= 3.0
    v_level := REGEXP_SUBSTR(v_course_code, '[0-9]');
    IF v_level = c_advanced_lvl AND NVL(v_gpa, 0) < c_advanced_gpa THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- ------------------------------------------------------------
-- Tests: each function called inside a SELECT
-- ------------------------------------------------------------

-- fn_seats_left for all courses
SELECT course_code,
       fn_seats_left(course_id) AS seats_left
FROM   courses
ORDER  BY course_id;

-- fn_letter_grade for enrollments 1 to 10
SELECT enrollment_id,
       score,
       fn_letter_grade(score) AS letter_grade
FROM   enrollments
WHERE  enrollment_id BETWEEN 1 AND 10
ORDER  BY enrollment_id;

-- fn_student_name and fn_student_average for students 1001 to 1010
SELECT student_id,
       fn_student_name(student_id)    AS student_name,
       fn_student_average(student_id) AS average_score
FROM   students
WHERE  student_id BETWEEN 1001 AND 1010
ORDER  BY student_id;

-- fn_can_enroll for students 1001 and 1016
SELECT s.student_id,
       c.course_code,
       fn_can_enroll(s.student_id, c.course_id) AS can_enroll
FROM   students s
CROSS  JOIN courses c
WHERE  s.student_id IN (1001, 1016)
AND    c.course_code IN ('CS101', 'CS501', 'ENG101')
ORDER  BY s.student_id, c.course_code;
