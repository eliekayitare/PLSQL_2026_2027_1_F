-- ============================================================================
-- File   : 02_functions.sql
-- Purpose: Phase 1 - Read-only helper functions for the AUCA Registrar Module
-- Author : Elissa Tuyumvire  ID: 29736
-- ============================================================================

-- ============================================================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a numeric score to a letter grade (A-F)
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A, B, C, D, F), or NULL when p_score is NULL
-- Rules   : R6, R9
-- Author  : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2 IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    ELSIF p_score >= 90 THEN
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
END fn_letter_grade;
/





-- ============================================================================
-- FUNCTION: fn_student_name
-- Purpose : Returns a student's full name (first and last name)
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (full name, or 'Unknown student' if ID does not exist)
-- Rules   : R9
-- Author  : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
    v_full_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
      INTO v_full_name
      FROM students
     WHERE student_id = p_student_id;

    RETURN v_full_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/





-- ============================================================================
-- FUNCTION: fn_seats_left
-- Purpose : Calculates available seats remaining in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments, or NULL if not found)
-- Rules   : R3, R9
-- Author  : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
    v_max_students courses.max_students%TYPE;
    v_enrolled     NUMBER;
BEGIN
    SELECT max_students
      INTO v_max_students
      FROM courses
     WHERE course_id = p_course_id;

    SELECT COUNT(*)
      INTO v_enrolled
      FROM enrollments
     WHERE course_id = p_course_id
       AND status = 'Active';

    RETURN v_max_students - v_enrolled;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/




-- ============================================================================
-- FUNCTION: fn_student_average
-- Purpose : Computes the average of a student's graded scores (2 decimals)
-- Params  : p_student_id IN enrollments.student_id%TYPE
-- Returns : NUMBER (rounded average, or NULL if no courses are graded)
-- Rules   : R7, R9
-- Author  : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN enrollments.student_id%TYPE
) RETURN NUMBER IS
    v_avg NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
      INTO v_avg
      FROM enrollments
     WHERE student_id = p_student_id
       AND score IS NOT NULL;

    RETURN v_avg;
END fn_student_average;
/





-- ============================================================================
-- FUNCTION: fn_can_enroll
-- Purpose : Validates whether a student is eligible to enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('OK', or first failed validation message in order)
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_exists      NUMBER;
    v_first_digit VARCHAR2(1);
BEGIN
    -- 1. Check student exists & 2. Check student status is Active (R1)
    BEGIN
        SELECT status, gpa
          INTO v_status, v_gpa
          FROM students
         WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    IF NVL(v_status, 'Inactive') <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. Check course exists
    BEGIN
        SELECT course_code
          INTO v_course_code
          FROM courses
         WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. Check duplicate enrollment in the same course (R2)
    SELECT COUNT(*)
      INTO v_exists
      FROM enrollments
     WHERE student_id = p_student_id
       AND course_id = p_course_id;

    IF v_exists > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- 5. Check remaining course capacity using fn_seats_left (R3)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. Check 500-level GPA requirement >= 3.0 (R4)
    v_first_digit := REGEXP_SUBSTR(v_course_code, '[0-9]');
    IF v_first_digit = '5' AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/





-- ----------------------------------------------------------------------------
-- SQL Verification Query: Call every Phase 1 function on real database rows
-- ----------------------------------------------------------------------------
SELECT e.enrollment_id,
       e.student_id,
       fn_student_name(e.student_id) AS student_name,
       c.course_code,
       e.score,
       fn_letter_grade(e.score) AS computed_grade,
       fn_student_average(e.student_id) AS student_avg,
       fn_seats_left(e.course_id) AS seats_left,
       fn_can_enroll(e.student_id, e.course_id) AS re_enroll_check
  FROM enrollments e
  JOIN courses c
    ON e.course_id = c.course_id
 ORDER BY e.enrollment_id
 FETCH FIRST 10 ROWS ONLY;