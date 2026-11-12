--02 FUNCTIONS.SQL
-- Phase 1: Helper functions
-- Author: MBABAZI KEZA Fidelis | ID: 20251SEN178

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules : R6
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2 IS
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

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 full name, or 'Unknown student' if the ID does not exist
-- Rules : none (supports the R8 messages)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2 IS
  v_name VARCHAR2(200);
BEGIN
  SELECT first_name || ' ' || last_name INTO v_name
  FROM   students WHERE student_id = p_student_id;
  RETURN v_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students - Active enrollments), NULL if course not found
-- Rules : R3
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
RETURN NUMBER IS
  v_max   courses.max_students%TYPE;
  v_count NUMBER;
BEGIN
  SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
  SELECT COUNT(*) INTO v_count FROM enrollments
   WHERE course_id = p_course_id AND status = 'Active';
  RETURN v_max - v_count;
EXCEPTION
  WHEN NO_DATA_FOUND THEN RETURN NULL;
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals), NULL if nothing is graded
-- Rules : R7
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE)
RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2) INTO v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id AND score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params : p_student_id IN students.student_id%TYPE,
--          p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK' or the first failing rule (STUDENT NOT FOUND,
--           STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED,
--           COURSE FULL, GPA TOO LOW)
-- Rules : R1, R2, R3, R4
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE)
RETURN VARCHAR2 IS
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_count  NUMBER;
BEGIN
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM students WHERE student_id = p_student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
  END;

  IF v_status <> 'Active' THEN RETURN 'STUDENT NOT ACTIVE'; END IF;

  BEGIN
    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
  END;

  SELECT COUNT(*) INTO v_count FROM enrollments
   WHERE student_id = p_student_id AND course_id = p_course_id;
  IF v_count > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

  IF fn_seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL'; END IF;

  IF REGEXP_SUBSTR(v_code, '[0-9]') = '5' AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- Proof that every function works inside SQL
SELECT course_code, fn_seats_left(course_id) AS seats_left FROM courses;
SELECT student_id, fn_student_name(student_id) AS name,
       fn_student_average(student_id) AS average FROM students;
SELECT enrollment_id, score, fn_letter_grade(score) AS letter FROM enrollments;
SELECT student_id, fn_can_enroll(student_id, 101) AS can_enroll_101 FROM students;
SELECT fn_student_name(9999) AS missing_student, fn_seats_left(999) AS missing_course FROM dual;
