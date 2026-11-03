-- INSY 8311 Database Development with PL/SQL
-- Assignment 4 (Project): The AUCA Registrar Module
-- Phase 1: Helper Functions
-- Lorie Altessa UGANJE - 28820
--
-- None of these functions change data, so all of them can be called
-- from a SELECT statement.

SET SERVEROUTPUT ON;

--------------------------------------PHASE 1: HELPER FUNCTIONS------------------------------------------
-----------fn_letter_grade---------------------------
-- CASE checks its WHEN branches top to bottom and stops at the first
-- match, so >= 90 must come before >= 80, and so on. The NULL check
-- comes first so an ungraded score returns NULL instead of 'F'.
-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2
IS
BEGIN
  RETURN CASE
    WHEN p_score IS NULL THEN NULL
    WHEN p_score >= 90 THEN 'A'
    WHEN p_score >= 80 THEN 'B'
    WHEN p_score >= 70 THEN 'C'
    WHEN p_score >= 60 THEN 'D'
    ELSE 'F'
  END;
END fn_letter_grade;
/

-----------fn_student_name---------------------------
-- SELECT INTO reads the name; if the ID does not exist it raises
-- NO_DATA_FOUND, which the handler turns into 'Unknown student'.
-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the ID
--           does not exist
-- Rules   : none (helper used in messages)
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
  v_first_name students.first_name%TYPE;
  v_last_name students.last_name%TYPE;
BEGIN
  SELECT first_name, last_name
  INTO v_first_name, v_last_name
  FROM students
  WHERE student_id = p_student_id;

  RETURN v_first_name || ' ' || v_last_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown student';
END fn_student_name;
/

-----------fn_seats_left---------------------------
-- First SELECT INTO gets max_students (NO_DATA_FOUND = no such course,
-- so NULL is returned). The COUNT(*) never raises NO_DATA_FOUND; it
-- counts only Active enrollments, as R3 says.
-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : number of free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - number of Active enrollments,
--           or NULL if the course does not exist
-- Rules   : R3
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
  v_max_students courses.max_students%TYPE;
  v_active NUMBER;
BEGIN
  SELECT max_students
  INTO v_max_students
  FROM courses
  WHERE course_id = p_course_id;

  SELECT COUNT(*)
  INTO v_active
  FROM enrollments
  WHERE course_id = p_course_id
    AND status = 'Active';

  RETURN v_max_students - v_active;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_seats_left;
/

-----------fn_student_average---------------------------
-- AVG ignores NULL scores and returns NULL when nothing is graded, so
-- this aggregate SELECT INTO always returns one row and the function
-- returns NULL for a student with no graded course.
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimal places, or NULL if the student
--           has no graded course
-- Rules   : R7 (input to the GPA calculation)
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
  v_average NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
  INTO v_average
  FROM enrollments
  WHERE student_id = p_student_id
    AND score IS NOT NULL;

  RETURN v_average;
END fn_student_average;
/

-----------fn_can_enroll---------------------------
-- The checks run in the order given in the brief and the function
-- returns as soon as one fails. Each lookup that may find no row has
-- its own small BEGIN/EXCEPTION block. R3 reuses fn_seats_left, and R4
-- takes the first digit of the course code with REGEXP_SUBSTR.
-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : decides whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK', or the first rule that fails, in this order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3 (through fn_seats_left), R4
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
  v_status students.status%TYPE;
  v_gpa students.gpa%TYPE;
  v_course_code courses.course_code%TYPE;
  v_existing NUMBER;
BEGIN
  -- Does the student exist?
  BEGIN
    SELECT status, gpa
    INTO v_status, v_gpa
    FROM students
    WHERE student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;

  -- R1: only Active students may enroll
  IF v_status IS NULL OR v_status <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  -- Does the course exist?
  BEGIN
    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  -- R2: not twice in the same course
  SELECT COUNT(*)
  INTO v_existing
  FROM enrollments
  WHERE student_id = p_student_id
    AND course_id = p_course_id;

  IF v_existing > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  -- R3: capacity
  IF fn_seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  -- R4: 500-level course needs GPA >= 3.0
  IF REGEXP_SUBSTR(v_course_code, '[0-9]') = '5' AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

--------------------------------------PHASE 1: TESTS-----------------------------------------------------
-----------Functions inside SQL---------------------------
-- One SELECT that calls every function on real enrollment rows. This
-- only works because the functions return SQL types (VARCHAR2 / NUMBER)
-- and do not change any data.
SELECT e.enrollment_id,
  fn_student_name(e.student_id) AS student_name,
  c.course_code,
  e.score,
  fn_letter_grade(e.score) AS letter_grade,
  fn_student_average(e.student_id) AS student_average,
  fn_seats_left(e.course_id) AS seats_left,
  fn_can_enroll(e.student_id, e.course_id) AS can_enroll
FROM enrollments e
JOIN courses c ON c.course_id = e.course_id
WHERE e.enrollment_id <= 10
ORDER BY e.enrollment_id;

-----------Edge cases---------------------------
-- Unknown IDs and a NULL score, plus the enrollment checks used later
-- in the Phase 4 test (T1, T3, T6, T7).
SELECT fn_student_name(9999) AS unknown_name,
  fn_seats_left(999) AS unknown_course_seats,
  fn_student_average(9999) AS unknown_average,
  fn_letter_grade(NULL) AS null_grade,
  fn_can_enroll(1010, 103) AS t1_check,
  fn_can_enroll(1016, 110) AS t3_check,
  fn_can_enroll(9999, 101) AS t6_check,
  fn_can_enroll(1030, 999) AS t7_check
FROM dual;

-----------Compilation status---------------------------
-- All five functions should show VALID.
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type = 'FUNCTION'
  AND object_name LIKE 'FN\_%' ESCAPE '\'
ORDER BY object_name;
