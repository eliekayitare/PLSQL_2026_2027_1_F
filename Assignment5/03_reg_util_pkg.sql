-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, side-effect-free functions (usable in SELECT)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS
FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
FUNCTION round_score  (p_score NUMBER) RETURN NUMBER;
FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
FUNCTION seats_left   (p_course_id NUMBER) RETURN NUMBER;
FUNCTION seats_left   (p_course_code VARCHAR2) RETURN NUMBER;
FUNCTION format_rwf   (p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS

-- HOW ORACLE PICKS A VERSION (overloading):
-- Oracle resolves an overloaded call at compile time by the NUMBER, TYPE and
-- DATATYPE FAMILY of the actual parameters (count, order, datatype family).
-- student_name(1001) matches the NUMBER version; student_name('Ann','Uwase')
-- matches the two-VARCHAR2 version; seats_left(103) vs seats_left('CS202')
-- differ by NUMBER vs VARCHAR2. Two versions that both take ONE NUMBER cannot
-- be told apart (only the parameter names or the return type would differ),
-- so the call would be ambiguous and Oracle raises PLS-00307.

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

--   letter_grade: R6. IN p_score. NULL in -> NULL out.
FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2 IS
BEGIN
RETURN CASE
WHEN p_score IS NULL                              THEN NULL
WHEN p_score >= reg_constants_pkg.c_grade_a_min  THEN 'A'
WHEN p_score >= reg_constants_pkg.c_grade_b_min  THEN 'B'
WHEN p_score >= reg_constants_pkg.c_grade_c_min  THEN 'C'
WHEN p_score >= reg_constants_pkg.c_grade_d_min  THEN 'D'
ELSE 'F'            
END;
END letter_grade;

--   round_score: R5. Rounds to the nearest step (0.5).
FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
BEGIN
RETURN ROUND(p_score / reg_constants_pkg.c_round_step)* reg_constants_pkg.c_round_step;
END round_score;

--   student_name v1: first + last name or 'Unknown student'.
FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
v_name VARCHAR2(200);
BEGIN
SELECT first_name || ' ' || last_name INTO v_name
FROM  students WHERE student_id = p_student_id;
RETURN v_name;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END student_name;

--   student_name v2: built from two parts, trimmed, proper case.
FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
BEGIN
RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
END student_name;

--   seats_left v1: max_students - Active enrollments; NULL if course missing.
FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
v_max  courses.max_students%TYPE;
v_used NUMBER;
BEGIN
SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
SELECT COUNT(*) INTO v_used
FROM  enrollments
WHERE  course_id = p_course_id
AND  status  = reg_constants_pkg.c_enroll_active;
RETURN v_max - v_used;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END seats_left;

--   seats_left v2: finds the id by code, then calls v1 (no duplicated logic).
FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
v_id courses.course_id%TYPE;
BEGIN
SELECT course_id INTO v_id FROM courses WHERE course_code = p_course_code;
RETURN seats_left(v_id);
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END seats_left;

--   format_rwf: 1500000 -> 'RWF 1,500,000'
FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
BEGIN
RETURN 'RWF ' || TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,999,990');
END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS

-- Proof that every function works inside one SELECT on real rows
SET LINESIZE 220
SELECT e.enrollment_id, e.score,reg_util_pkg.letter_grade(e.score) AS grade,
reg_util_pkg.round_score(e.score + 0.3) AS rounded,
reg_util_pkg.student_name(s.student_id) AS name_v1,
reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,
reg_util_pkg.seats_left(c.course_id) AS seats_v1,
reg_util_pkg.seats_left(c.course_code) AS seats_v2,
reg_util_pkg.format_rwf(c.credits * 150000) AS fee
FROM  enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE  ROWNUM <= 10;
