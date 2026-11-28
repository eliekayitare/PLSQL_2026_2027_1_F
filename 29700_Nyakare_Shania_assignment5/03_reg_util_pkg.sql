-- ============================================================================
-- SCRIPT: 03_reg_util_pkg.sql
-- PHASE : Phase 2 - reg_util_pkg 
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only functions (grades, rounding, names, seats, money)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================

-- How Oracle knows which version to run (overloading):
-- Oracle compares the number and the data types of the arguments in the call
-- with the parameters of each version.
-- student_name(NUMBER) -> one argument
-- student_name(VARCHAR2,VARCHAR2) -> two arguments
-- seats_left(NUMBER) -> a course id
-- seats_left(VARCHAR2) -> a course code
-- Two versions that both take a single NUMBER parameter would have the same
-- signature. Oracle could not choose between them, so they would not work
-- (the call is ambiguous). Only the parameter names differ, and names are
-- not used to choose the version.
-- None of the functions changes data, so all can be used inside a SELECT.

CREATE OR REPLACE PACKAGE reg_util_pkg AS
    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;
    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name (p_first_name IN VARCHAR2, p_last_name  IN VARCHAR2) RETURN VARCHAR2;
    FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;
    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;
    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

-- ------------------------------------------------------------------------
-- letter_grade
-- Purpose : letter grade of a score
-- Params  : p_score - the score (NULL gives NULL)
-- Rules   : R6 (bounds come from reg_constants_pkg)
-- ------------------------------------------------------------------------

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS
FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
BEGIN
    RETURN CASE
        WHEN p_score IS NULL THEN NULL
        WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
        WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
        WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
        WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
        ELSE 'F'
END;
END letter_grade;

    -- ------------------------------------------------------------------------
    -- round_score
    -- Purpose : score rounded to the nearest rounding step (0.5)
    -- Params  : p_score - the score
    -- Rules   : R5
    -- ------------------------------------------------------------------------
FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
BEGIN
        RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
           * reg_constants_pkg.c_round_step;
END round_score;

-- ------------------------------------------------------------------------
-- student_name (version 1)
-- Purpose : first and last name of a student
-- Params  : p_student_id - the student id
-- Rules   : returns 'Unknown student' when the student does not exist
-- ------------------------------------------------------------------------

FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
BEGIN
SELECT first_name || ' ' || last_name
INTO v_name
FROM students
WHERE student_id = p_student_id;
    RETURN v_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown student';
END student_name;

-- ------------------------------------------------------------------------
-- student_name (version 2)
-- Purpose : the two name parts trimmed and in proper case
-- Params  : p_first_name, p_last_name
-- ------------------------------------------------------------------------

FUNCTION student_name (p_first_name IN VARCHAR2, p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
END student_name;

-- ------------------------------------------------------------------------
-- seats_left (version 1)
-- Purpose: max_students minus the Active enrollments of the course
-- Params: p_course_id - the course id
-- Rules: R3; NULL when the course does not exist
-- ------------------------------------------------------------------------
FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
    v_max  courses.max_students%TYPE;
    v_used NUMBER;
BEGIN
    SELECT max_students
    INTO v_max
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_used
    FROM enrollments
    WHERE course_id = p_course_id
    AND status = reg_constants_pkg.c_status_active;

    RETURN v_max - v_used;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END seats_left;

-- ------------------------------------------------------------------------
-- seats_left (version 2)
-- Purpose: same result, found by course code
-- Params: p_course_code - the course code
-- Rules: calls version 1, the calculation is not repeated
-- ------------------------------------------------------------------------
    
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
BEGIN
    SELECT course_id
    INTO v_course_id
    FROM courses
    WHERE course_code = p_course_code;

    RETURN seats_left(v_course_id);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END seats_left;

-- ------------------------------------------------------------------------
-- format_rwf
-- Purpose : amount as text, for example 'RWF 1,500,000'
-- Params  : p_amount - the amount
-- ------------------------------------------------------------------------
    
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
BEGIN
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
END format_rwf;

END reg_util_pkg;
/

-- ============================================================================
-- Proof: every function called inside one SELECT on real rows
-- ============================================================================

SELECT
    e.enrollment_id,
    reg_util_pkg.student_name(s.student_id) AS name_v1,
    reg_util_pkg.student_name(s.first_name, s.last_name)AS name_v2,
    e.score,
    reg_util_pkg.round_score(e.score) AS rounded,
    reg_util_pkg.letter_grade(e.score) AS grade,
    reg_util_pkg.seats_left(c.course_id) AS left_by_id,
    reg_util_pkg.seats_left(c.course_code) AS left_by_code,
    reg_util_pkg.format_rwf(c.credits * 150000) AS course_fee
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE ROWNUM <= 10;