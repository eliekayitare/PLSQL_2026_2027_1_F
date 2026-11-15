-- =====================================================================
-- FILE    : 02_functions.sql
-- PHASE   : 1 - Helper functions (20 points)
-- PROJECT : Assignment 4 - AUCA Registrar Module
-- COURSE  : INSY 8311 - Database Development with PL/SQL
-- AUTHOR  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- SUMMARY : Five functions that the procedures and the Registrar's SQL
--           queries can call. None of them changes data: there is no
--           INSERT, UPDATE, DELETE, COMMIT or ROLLBACK (R9).
-- RUN     : Run Script (F5) after 01_setup_and_baseline.sql.
-- =====================================================================
SET SERVEROUTPUT ON

-- ============================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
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

-- ============================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 name, or 'Unknown student' if the ID does not exist
-- Rules   : none (used in enrollment messages)
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
  v_name VARCHAR2(120);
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

-- ============================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students minus Active enrollments,
--           NULL if the course does not exist
-- Rules   : R3
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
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
     AND status = 'Active';

  RETURN v_max - v_active;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_seats_left;
/

-- ============================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, NULL if nothing is graded
-- Rules   : R7 (input to the GPA calculation)
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  -- AVG ignores NULL scores. With no graded rows the result is NULL.
  SELECT ROUND(AVG(score), 2)
    INTO v_avg
    FROM enrollments
   WHERE student_id = p_student_id
     AND score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/

-- ============================================
-- FUNCTION: fn_can_enroll
-- Purpose : decides whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', or the first rule that fails, checked in order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE' (R1),
--           'COURSE NOT FOUND', 'ALREADY ENROLLED' (R2),
--           'COURSE FULL' (R3), 'GPA TOO LOW' (R4)
-- Rules   : R1, R2, R3, R4
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_course_code courses.course_code%TYPE;
  v_count       NUMBER;
BEGIN
  -- Check 1: the student exists
  BEGIN
    SELECT status, gpa
      INTO v_status, v_gpa
      FROM students
     WHERE student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;

  -- Check 2 (R1): the student is Active
  IF NVL(v_status, ' ') <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  -- Check 3: the course exists
  BEGIN
    SELECT course_code
      INTO v_course_code
      FROM courses
     WHERE course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  -- Check 4 (R2): the student is not already enrolled in this course
  SELECT COUNT(*)
    INTO v_count
    FROM enrollments
   WHERE student_id = p_student_id
     AND course_id  = p_course_id;
  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  -- Check 5 (R3): seats left, using fn_seats_left (not repeated logic)
  IF fn_seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  -- Check 6 (R4): a 500-level course (first digit of the number is 5)
  -- needs a GPA of at least 3.0
  IF SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1) = '5'
     AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- ---------------------------------------------------------------------
-- TEST 1: one SELECT that calls all five functions on real rows
-- ---------------------------------------------------------------------
SELECT s.student_id,
       fn_student_name(s.student_id)                     AS student_name,
       fn_student_average(s.student_id)                  AS average_score,
       fn_letter_grade(fn_student_average(s.student_id)) AS letter_grade,
       c.course_code,
       fn_seats_left(c.course_id)                        AS seats_left,
       fn_can_enroll(s.student_id, c.course_id)          AS can_enroll
  FROM students s
  CROSS JOIN courses c
 WHERE s.student_id IN (1001, 1010, 1016)
   AND c.course_id  IN (101, 103, 110)
 ORDER BY s.student_id, c.course_code;

-- ---------------------------------------------------------------------
-- TEST 2: the "not found" and NULL paths
-- ---------------------------------------------------------------------
SELECT fn_student_name(9999)    AS unknown_student,
       fn_seats_left(999)       AS missing_course,
       fn_can_enroll(9999, 101) AS not_found,
       fn_letter_grade(NULL)    AS null_grade
  FROM dual;
