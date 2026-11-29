-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared helper functions (grades, rounding, names,
--           seats left, money format); none of them changes data
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER;
FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
FUNCTION student_name (
    p_first_name IN VARCHAR2,
    p_last_name IN VARCHAR2
) RETURN VARCHAR2;
FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
-- -----------------------------------------------------------------
-- HOW ORACLE KNOWS WHICH VERSION TO RUN (overloading)--
-- Two subprograms may share one name in a package when their
-- parameter lists differ in the NUMBER of parameters, in their ORDER,
-- or in the DATATYPE FAMILY of at least one parameter. Oracle looks
-- at the arguments of each call and picks the matching list:
--    student_name(1001) one NUMBER  -> version 1
--    student_name('Alice', 'Johnson') two VARCHAR2    -> version 2
--    seats_left(103) a NUMBER -> version 1
--    seats_left('CS202') a string -> version 2
--
    -- Two versions that both take a single NUMBER would not work. A call
-- like seats_left(103) fits both of them equally well, so Oracle
-- cannot choose and the call fails to compile with PLS-00307 ("too
-- many declarations match this call"). Parameter names, IN/OUT modes
-- and the RETURN type are not used to tell versions apart, only the
-- count, the order and the datatype family. Even NUMBER and INTEGER
-- belong to the same family, so changing one of them would not help.
-- -----------------------------------------------------------------
END reg_util_pkg;
/ SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS -- ---------------------------------------------------------------
    -- FUNCTION letter_grade
    -- Purpose : converts a score to a letter grade (NULL for a NULL score)
    -- Params  : p_score IN NUMBER
    -- Rules   : R6
    -- ---------------------------------------------------------------
    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS BEGIN RETURN CASE
        WHEN p_score IS NULL THEN NULL
        WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
        WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
        WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
        WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
        ELSE 'F'
    END;
END letter_grade;
-- ---------------------------------------------------------------
-- FUNCTION round_score
-- Purpose : rounds a score to the nearest 0.5 (NULL for a NULL score)
-- Params  : p_score IN NUMBER
-- Rules   : R5
-- ---------------------------------------------------------------
FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS BEGIN RETURN ROUND(p_score / reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
END round_score;
-- ---------------------------------------------------------------
-- FUNCTION student_name (version 1)
-- Purpose : first and last name of a student, or 'Unknown student'
-- Params  : p_student_id IN NUMBER
-- Rules   : none
-- ---------------------------------------------------------------
FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS v_first students.first_name %TYPE;
v_last students.last_name %TYPE;
BEGIN
SELECT first_name,
    last_name INTO v_first,
    v_last
FROM students
WHERE student_id = p_student_id;
RETURN v_first || ' ' || v_last;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END student_name;
-- ---------------------------------------------------------------
-- FUNCTION student_name (version 2)
-- Purpose : builds a trimmed, proper-case name from two parts
-- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
-- Rules   : none
-- ---------------------------------------------------------------
FUNCTION student_name (
    p_first_name IN VARCHAR2,
    p_last_name IN VARCHAR2
) RETURN VARCHAR2 IS BEGIN RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
END student_name;
-- ---------------------------------------------------------------
-- FUNCTION seats_left (version 1)
-- Purpose : max_students minus the Active enrollments of a course,
--           NULL if the course does not exist
-- Params  : p_course_id IN NUMBER
-- Rules   : R3
-- ---------------------------------------------------------------
FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS v_max courses.max_students %TYPE;
v_taken NUMBER;
BEGIN
SELECT max_students INTO v_max
FROM courses
WHERE course_id = p_course_id;
SELECT COUNT(*) INTO v_taken
FROM enrollments
WHERE course_id = p_course_id
    AND status = reg_constants_pkg.c_enrollment_active;
RETURN v_max - v_taken;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END seats_left;
-- ---------------------------------------------------------------
-- FUNCTION seats_left (version 2)
-- Purpose : the same result found by course code (calls version 1)
-- Params  : p_course_code IN VARCHAR2
-- Rules   : R3
-- ---------------------------------------------------------------
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS v_course_id courses.course_id %TYPE;
BEGIN
SELECT course_id INTO v_course_id
FROM courses
WHERE UPPER(course_code) = UPPER(p_course_code);
RETURN seats_left(v_course_id);
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END seats_left;
-- ---------------------------------------------------------------
-- FUNCTION format_rwf
-- Purpose : shows an amount as text, e.g. 'RWF 1,500,000'
-- Params  : p_amount IN NUMBER
-- Rules   : R10
-- ---------------------------------------------------------------
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS BEGIN IF p_amount IS NULL THEN RETURN NULL;
END IF;
RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
END format_rwf;
END reg_util_pkg;
/ SHOW ERRORS
SELECT object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG'
ORDER BY object_type;
SET LINESIZE 220
SET PAGESIZE 50 COLUMN name_by_id FORMAT A15 COLUMN name_by_parts FORMAT A15 COLUMN course_code FORMAT A8 COLUMN grade FORMAT A5 COLUMN course_tuition FORMAT A15
SELECT s.student_id,
    reg_util_pkg.student_name(s.student_id) AS name_by_id,
    reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
    c.course_code,
    e.score,
    reg_util_pkg.letter_grade(e.score) AS grade,
    reg_util_pkg.round_score(e.score + 0.3) AS rounded_plus_03,
    reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    reg_util_pkg.format_rwf(c.credits * 150000) AS course_tuition
FROM students s
    JOIN enrollments e ON e.student_id = s.student_id
    JOIN courses c ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1003
ORDER BY s.student_id,
    c.course_code;
COLUMN grade_of_null FORMAT A13 COLUMN unknown_student FORMAT A16 COLUMN proper_case FORMAT A14 COLUMN money FORMAT A15
SELECT reg_util_pkg.letter_grade(NULL) AS grade_of_null,
    reg_util_pkg.student_name(9999) AS unknown_student,
    reg_util_pkg.student_name('  aLICE ', ' johnSON') AS proper_case,
    reg_util_pkg.seats_left(999) AS missing_course,
    reg_util_pkg.format_rwf(1500000) AS money
FROM dual;