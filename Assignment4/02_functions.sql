SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 200

--Phase 1
---- ===========================================
---- FUNCTION: fn_letter_grade
---- Purpose : converts a score to a letter grade
---- Params  : p_score IN NUMBER
---- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
---- Rules   : R6
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
p_score IN NUMBER)RETURN VARCHAR2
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
---- ===========================================
---- FUNCTION: fn_student_name
---- Purpose : first and last name of a student
---- Params  : p_student_id IN students.student_id%TYPE
---- Returns : VARCHAR2 ('first last'), or 'Unknown student' if the ID does not exist
---- Rules   : none (read-only lookup)
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
p_student_id IN students.student_id%TYPE) RETURN VARCHAR2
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
END fn_student_name;
/
---- ===========================================
---- FUNCTION: fn_seats_left
---- Purpose : max_students minus the number of Active enrollments
---- Params  : p_course_id IN courses.course_id%TYPE
---- Returns : NUMBER, or NULL if the course does not exist
---- Rules   : R3
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
p_course_id IN courses.course_id%TYPE) RETURN NUMBER
IS
v_max courses.max_students%TYPE;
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
AND status    = 'Active';
RETURN v_max - v_active;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN NULL;
END fn_seats_left;
/
---- ===========================================
---- FUNCTION: fn_student_average
---- Purpose : average of the student's graded scores
---- Params  : p_student_id IN students.student_id%TYPE
---- Returns : NUMBER rounded to 2 decimals, or NULL if nothing is graded
---- Rules   : R7 (supports the GPA calculation)
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
p_student_id IN students.student_id%TYPE) RETURN NUMBER
IS
v_avg NUMBER;
BEGIN
SELECT ROUND(AVG(score), 2)
INTO v_avg
FROM enrollments
WHERE student_id = p_student_id
AND score IS NOT NULL;
RETURN v_avg;  -- AVG of no rows is NULL, so NULL is returned when nothing is graded
END fn_student_average;
/
---- ===========================================
---- FUNCTION: fn_can_enroll
---- Purpose : checks whether a student may enroll in a course
---- Params  : p_student_id IN students.student_id%TYPE
----           p_course_id  IN courses.course_id%TYPE
---- Returns : VARCHAR2: 'OK' or the first failing rule, in this order:
----           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
----           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
----           (VARCHAR2, not BOOLEAN, so it can be used in SQL and carry the reason)
---- Rules   : R1, R2, R3, R4
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
p_student_id IN students.student_id%TYPE,
p_course_id  IN courses.course_id%TYPE) RETURN VARCHAR2
IS
v_status  students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
v_already NUMBER;
v_seats NUMBER;
BEGIN
  -- student exists?
BEGIN
SELECT status, gpa
INTO v_status, v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'STUDENT NOT FOUND';
END;
  -- R1
IF v_status <> 'Active' THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;
  -- course exists?
BEGIN
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'COURSE NOT FOUND';
END;
  -- R2
SELECT COUNT(*)
INTO v_already
FROM enrollments
WHERE student_id = p_student_id
AND course_id  = p_course_id;
IF v_already > 0 THEN
RETURN 'ALREADY ENROLLED';
END IF;
  -- R3 (reuse fn_seats_left)
v_seats := fn_seats_left(p_course_id);
IF v_seats <= 0 THEN
RETURN 'COURSE FULL';
END IF;
  -- R4: first digit of the number in the course code is 5 (e.g. CS501)
IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = '5'
AND NVL(v_gpa, 0) < 3.0 THEN
RETURN 'GPA TOO LOW';
END IF;
RETURN 'OK';
END fn_can_enroll;
/
---- ===========================================
---- Proof: every function called inside SQL on real rows
---- ===========================================
SELECT course_code,
       course_name,
       fn_seats_left(course_id) AS seats_left
FROM courses
ORDER  BY course_id;
SELECT student_id,
       fn_student_name(student_id)AS student_name,
       fn_student_average(student_id)AS average_score,
       fn_letter_grade(fn_student_average(student_id)) AS average_grade,
       fn_can_enroll(student_id, 103)AS can_enroll_103
FROM   students
WHERE  student_id IN (1001, 1010, 1016, 1049, 1020)
ORDER  BY student_id;
SELECT fn_student_name(9999)AS unknown_student,
       fn_seats_left(999)AS seats_unknown_course,
       fn_letter_grade(NULL)AS grade_of_null,
       fn_can_enroll(9999, 101)AS no_such_student,
       fn_can_enroll(1030, 999)AS no_such_course
FROM dual;