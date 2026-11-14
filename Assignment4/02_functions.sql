--===========================================================
-- 02_functions.sql   (Phase 1: Helper functions)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- Rule R9 : no COMMIT / ROLLBACK. These functions only READ data,
--           so they can be called from SELECT statements.
-- ===========================================================
SET SERVEROUTPUT ON;
--=====================================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F),or NULL when p_score is NULL
-- Rules   : R6
-- Author  :Nadia Niyompano | ID:29124
--=======================================================
CREATE OR REPLACE FUNCTION fn_letter_grade(p_score IN NUMBER)RETURN VARCHAR2 IS
BEGIN
IF p_score IS NULL THEN RETURN NULL;
    ELSIF p_score >= 90 THEN RETURN 'A';
    ELSIF p_score >= 80 THEN RETURN 'B';
    ELSIF p_score >= 70 THEN RETURN 'C';
    ELSIF p_score >= 60 THEN RETURN 'D';
    ELSE RETURN 'F';
    END IF;
END fn_letter_grade;
/
SELECT enrollment_id, score, fn_letter_grade(score) AS letter FROM enrollments;
--=====================================================
--FUNCTION: fn_student_name 
-- Purpose :returns first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 name, or 'Unknown student'
-- Rules   : none
-- Author  :Nadia Niyompano | ID:29124
--=====================================================
CREATE OR REPLACE FUNCTION fn_student_name(p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2 IS
v_name VARCHAR2(200);
BEGIN
SELECT first_name || ' ' || last_name INTO v_name
FROM  students
WHERE  student_id = p_student_id;
RETURN v_name;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END fn_student_name;
/
SELECT student_id, fn_student_name(student_id) AS name,
       fn_student_average(student_id) AS avg_score FROM students;
--===========================================================
-- FUNCTION: fn_seats_left
-- Purpose : free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students - Active enrollments), NULL if no course
-- Rules   : R3
--Author  :Nadia Niyompano | ID:29124
--==============================================================
CREATE OR REPLACE FUNCTION fn_seats_left(p_course_id IN courses.course_id%TYPE)
RETURN NUMBER IS
v_max courses.max_students%TYPE;
v_cnt NUMBER;

BEGIN
SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
SELECT COUNT(*) INTO v_cnt FROM enrollments
WHERE course_id = p_course_id AND status = 'Active';
RETURN v_max - v_cnt;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END fn_seats_left;
/
SELECT course_code, fn_seats_left(course_id) AS seats_left FROM courses;

--======================================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals), NULL if nothing graded
-- Rules   : R7
-- Author  :Nadia Niyompano | ID:29124
--========================================================
CREATE OR REPLACE FUNCTION fn_student_average(p_student_id IN students.student_id%TYPE)
RETURN NUMBER IS
v_avg NUMBER;
BEGIN
SELECT ROUND(AVG(score), 2) INTO v_avg FROM   enrollments
WHERE  student_id = p_student_id AND score IS NOT NULL;
RETURN v_avg;
END fn_student_average;
/
--===========================================================
--FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE,p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule
-- Rules   : R1, R2, R3, R4
-- Author  :Nadia Niyompano | ID:29124
--===========================================================
CREATE OR REPLACE FUNCTION fn_can_enroll( p_student_id IN students.student_id%TYPE,
 p_course_id  IN courses.course_id%TYPE)RETURN VARCHAR2 IS

v_status students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
v_cnt NUMBER;
BEGIN
--1) Does the student exist?  (and fetch status + GPA for later checks)
BEGIN
SELECT status, gpa INTO v_status, v_gpa FROM   students WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
END;
--2) R1: only Active students (NVL so a NULL status also fails)
IF v_status <> 'Active' THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;
--3) Does the course exist?  (and fetch its code)
BEGIN
SELECT course_code INTO v_code
FROM courses WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
END;
--4) R2: already enrolled?  Any status counts, because UNIQUE(student_id, course_id)
--    would block a second row whatever the first row's status is.
SELECT COUNT(*) INTO v_cnt FROM  enrollments
WHERE  student_id = p_student_id AND course_id = p_course_id;
IF v_cnt > 0 THEN
RETURN 'ALREADY ENROLLED';
END IF;
--5) R3: any seat left?  Reuse fn_seats_left instead of repeating its query.
IF fn_seats_left(p_course_id) <= 0 THEN
RETURN 'COURSE FULL';
END IF;
-- 6) R4: 500-level course needs GPA >= 3.0.
IF REGEXP_SUBSTR(v_code, '[0-9]') = '5' AND NVL(v_gpa, 0) < 3.0 THEN
 RETURN 'GPA TOO LOW';
END IF;
RETURN 'OK';
END fn_can_enroll;
/
SELECT s.student_id, c.course_id, fn_can_enroll(s.student_id, c.course_id) AS can_enroll
FROM   students s, courses c
WHERE  s.student_id IN (1001, 1010) AND c.course_id IN (101, 103);

--Compile check: every row must say VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL')
ORDER  BY object_name;
--PROOF THAT THE FUNCTION WORK INSIDE SQL
SELECT course_code, fn_seats_left(course_id) AS seats_left FROM courses;
SELECT student_id, fn_student_name(student_id) AS name,
       fn_student_average(student_id) AS avg_score FROM students;
SELECT enrollment_id, score, fn_letter_grade(score) AS letter FROM enrollments;
SELECT s.student_id, c.course_id, fn_can_enroll(s.student_id, c.course_id) AS can_enroll
FROM   students s, courses c
WHERE  s.student_id IN (1001, 1010) AND c.course_id IN (101, 103);

--ON this phase 1(function helper) calling every function produced a large output so i sorted in one proof
--so i put the output of proof
--