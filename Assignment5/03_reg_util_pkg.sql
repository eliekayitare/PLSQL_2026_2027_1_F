SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared helper functions (grades, rounding, names, seats,
--           money format). None of them changes data, so all of them
--           can be used inside a SELECT
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

-- How does Oracle know which version to run?
-- When a call is compiled, Oracle looks at the NUMBER and the DATA TYPES
-- of the parameters you pass and picks the version that matches them.
-- student_name(1010) has one NUMBER, student_name('Ada', 'Lovelace') has
-- two VARCHAR2 values, so they are different. seats_left(103) has a NUMBER
-- and seats_left('CS202') has a VARCHAR2, so they are different too.
-- Two versions that both take a single NUMBER parameter would NOT work:
-- the parameter lists look the same, and the parameter names, the modes
-- and the return type do not count. Oracle could not choose between them
-- and would stop with an error (PLS-00307, too many declarations match).

FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;

FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER;

FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;

FUNCTION student_name (p_first_name IN VARCHAR2,
p_last_name  IN VARCHAR2) RETURN VARCHAR2;

FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;

FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

-- -------------------------------------------
-- FUNCTION: letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), NULL for a NULL score
-- Rules   : R6
-- -------------------------------------------
FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2
IS
BEGIN
RETURN CASE
WHEN p_score IS NULL                           THEN NULL
WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
ELSE 'F'
END;
END letter_grade;

-- -------------------------------------------
-- FUNCTION: round_score
-- Purpose : rounds a score to the nearest step (0.5)
-- Params  : p_score IN NUMBER
-- Returns : NUMBER, NULL for a NULL score
-- Rules   : R5
-- -------------------------------------------
FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER
IS
BEGIN
IF p_score IS NULL THEN
RETURN NULL;
END IF;
RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
* reg_constants_pkg.c_round_step;
END round_score;

-- -------------------------------------------
-- FUNCTION: student_name (version 1, by ID)
-- Purpose : first and last name of a student
-- Params  : p_student_id IN NUMBER
-- Returns : VARCHAR2 ('First Last'), or 'Unknown student'
-- Rules   : none (used in messages)
-- -------------------------------------------
FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2
IS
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

-- -------------------------------------------
-- FUNCTION: student_name (version 2, by two parts)
-- Purpose : builds a name from a first and a last name, trimmed and
--           in proper case
-- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
-- Returns : VARCHAR2
-- Rules   : none
-- -------------------------------------------
FUNCTION student_name (p_first_name IN VARCHAR2,
p_last_name  IN VARCHAR2) RETURN VARCHAR2
IS
BEGIN
RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
END student_name;

-- -------------------------------------------
-- FUNCTION: seats_left (version 1, by course ID)
-- Purpose : seats still free in a course
-- Params  : p_course_id IN NUMBER
-- Returns : NUMBER (max_students - Active enrollments),
--           NULL if the course does not exist
-- Rules   : R3
-- -------------------------------------------
FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER
IS
v_max    courses.max_students%TYPE;
v_active NUMBER;
BEGIN
SELECT max_students
INTO v_max
FROM courses
WHERE course_id = p_course_id;

SELECT COUNT(*)
INTO v_active
FROM enrollments
WHERE course_id = p_course_id
AND status    = reg_constants_pkg.c_enrollment_active;

RETURN v_max - v_active;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN NULL;
END seats_left;

-- -------------------------------------------
-- FUNCTION: seats_left (version 2, by course code)
-- Purpose : finds the course ID from the code, then calls version 1
-- Params  : p_course_code IN VARCHAR2
-- Returns : NUMBER, NULL if the course does not exist
-- Rules   : R3
-- -------------------------------------------
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER
IS
v_course_id courses.course_id%TYPE;
BEGIN
SELECT course_id
INTO v_course_id
FROM courses
WHERE course_code = UPPER(TRIM(p_course_code));

RETURN seats_left(v_course_id);   -- version 1, nothing is repeated
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN NULL;
END seats_left;

-- -------------------------------------------
-- FUNCTION: format_rwf
-- Purpose : writes an amount as text, for example 'RWF 1,500,000'
-- Params  : p_amount IN NUMBER
-- Returns : VARCHAR2
-- Rules   : R10 (display of tuition)
-- -------------------------------------------
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2
IS
BEGIN
RETURN 'RWF ' || TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990');
END format_rwf;

END reg_util_pkg;
/

-- -------------------------------------------
-- Proof: one query that calls every function on real rows
-- (the 150000 below is only for this test query, the packages use the constant)
-- -------------------------------------------
SELECT s.student_id,
reg_util_pkg.student_name(s.student_id)                      AS name_by_id,
reg_util_pkg.student_name(s.first_name, s.last_name)         AS name_by_parts,
c.course_code,
e.score,
reg_util_pkg.round_score(e.score + 0.3)                      AS rounded,
reg_util_pkg.letter_grade(e.score)                           AS letter,
reg_util_pkg.seats_left(c.course_id)                         AS seats_by_id,
reg_util_pkg.seats_left(c.course_code)                       AS seats_by_code,
reg_util_pkg.format_rwf(c.credits * 150000)                  AS course_tuition
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
JOIN courses c     ON c.course_id  = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1005
ORDER BY s.student_id, c.course_code;

-- Check that the package compiled
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG'
ORDER BY object_type;