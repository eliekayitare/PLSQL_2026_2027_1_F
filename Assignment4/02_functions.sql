-- ===========================================
-- PHASE 1: Helper Functions
-- Script : 02_functions.sql
-- ===========================================
-- Author : Nsabimana Gervais | ID: 29193
-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS BEGIN IF p_score IS NULL THEN RETURN NULL;
ELSIF p_score >= 90 THEN RETURN 'A';
ELSIF p_score >= 80 THEN RETURN 'B';
ELSIF p_score >= 70 THEN RETURN 'C';
ELSIF p_score >= 60 THEN RETURN 'D';
ELSE RETURN 'F';
END IF;
END fn_letter_grade;
/ -- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, 'Unknown student' if the ID does not exist
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name(p_student_id IN students.student_id %TYPE) RETURN VARCHAR2 IS v_name VARCHAR2(100);
BEGIN
SELECT first_name || ' ' || last_name INTO v_name
FROM students
WHERE student_id = p_student_id;
RETURN v_name;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END fn_student_name;
/ -- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : returns seats left for a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, NULL if the course does not exist
-- Rules   : R3
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left(p_course_id IN courses.course_id %TYPE) RETURN NUMBER IS v_max courses.max_students %TYPE;
v_active NUMBER;
BEGIN
SELECT max_students INTO v_max
FROM courses
WHERE course_id = p_course_id;
SELECT COUNT(*) INTO v_active
FROM enrollments
WHERE course_id = p_course_id
    AND status = 'Active';
RETURN v_max - v_active;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END fn_seats_left;
/ -- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : returns average of student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER, NULL if nothing is graded
-- Rules   : R7 component
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average(p_student_id IN students.student_id %TYPE) RETURN NUMBER IS v_avg NUMBER;
BEGIN
SELECT AVG(score) INTO v_avg
FROM enrollments
WHERE student_id = p_student_id
    AND score IS NOT NULL;
RETURN ROUND(v_avg, 2);
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END fn_student_average;
/ -- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks if student can enroll in course
-- Params  : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK' or first rule that fails
-- Rules   : R1, R2, R3, R4
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll(
        p_student_id IN students.student_id %TYPE,
        p_course_id IN courses.course_id %TYPE
    ) RETURN VARCHAR2 IS v_status students.status %TYPE;
v_count NUMBER;
v_course_code courses.course_code %TYPE;
v_gpa students.gpa %TYPE;
BEGIN -- Check Student Exists & Status (R1)
BEGIN
SELECT status,
    gpa INTO v_status,
    v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
END;
IF v_status <> 'Active' THEN RETURN 'STUDENT NOT ACTIVE';
END IF;
-- Check Course Exists
BEGIN
SELECT course_code INTO v_course_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
END;
-- Check Already Enrolled (R2)
SELECT COUNT(*) INTO v_count
FROM enrollments
WHERE student_id = p_student_id
    AND course_id = p_course_id;
IF v_count > 0 THEN RETURN 'ALREADY ENROLLED';
END IF;
-- Check Course Full (R3, using fn_seats_left)
IF fn_seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL';
END IF;
-- Check GPA for 500-level courses (R4, e.g., CS501)
IF SUBSTR(
    REGEXP_REPLACE(v_course_code, '[^0-9]', ''),
    1,
    1
) = '5' THEN IF NVL(v_gpa, 0) < 3.0 THEN RETURN 'GPA TOO LOW';
END IF;
END IF;
RETURN 'OK';
END fn_can_enroll;
/ -- ===========================================
-- VERIFICATION SELECT STATEMENT (Phase 1)
-- ===========================================
SET LINESIZE 200;
SET PAGESIZE 100;
SELECT course_id,
    course_code,
    fn_seats_left(course_id) AS seats_left,
    fn_student_name(1001) AS sample_student_name,
    fn_letter_grade(88.5) AS sample_grade,
    fn_student_average(1001) AS sample_avg,
    fn_can_enroll(1001, course_id) AS sample_can_enroll
FROM courses
WHERE ROWNUM <= 5;