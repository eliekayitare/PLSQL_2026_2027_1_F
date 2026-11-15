



-- ============================================================
-- Phase 1: Helper functions (none of them change data)
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Ingabire Alicia| ID: 20251SEN126
-- ============================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2 IS
BEGIN
  RETURN CASE
           WHEN p_score IS NULL THEN NULL
           WHEN p_score >= 90   THEN 'A'
           WHEN p_score >= 80   THEN 'B'
           WHEN p_score >= 70   THEN 'C'
           WHEN p_score >= 60   THEN 'D'
           ELSE 'F'
         END;
END fn_letter_grade;
/

-- ============================================
-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 name, or 'Unknown student' if ID does not exist
-- Rules   : none
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
  v_name VARCHAR2(101);
BEGIN
  SELECT first_name || ' ' || last_name
  INTO   v_name
  FROM   students
  WHERE  student_id = p_student_id;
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
-- Returns : NUMBER = max_students - Active enrollments;
--           NULL if the course does not exist
-- Rules   : R3
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
  v_max   courses.max_students%TYPE;
  v_taken NUMBER;
BEGIN
  SELECT max_students INTO v_max
  FROM   courses
  WHERE  course_id = p_course_id;
 
  SELECT COUNT(*) INTO v_taken
  FROM   enrollments
  WHERE  course_id = p_course_id
  AND    status = 'Active';
 
  RETURN v_max - v_taken;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_seats_left;
/

-- ============================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals; NULL if nothing is graded
-- Rules   : R7 (basis of the GPA)
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    score IS NOT NULL;
  RETURN v_avg;           
END fn_student_average;
/

 -- ============================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks the enrollment rules in a fixed order
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule:
--           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
--           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- Rules   : R1, R2, R3, R4
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
  c_active_status CONSTANT students.status%TYPE := 'Active';
  c_advanced_lvl  CONSTANT VARCHAR2(1)          := '5';
  c_min_gpa       CONSTANT students.gpa%TYPE    := 3.0;
 
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_count  NUMBER;
  v_seats  NUMBER;
BEGIN

  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
  END;
 
  -- R1
  IF v_status IS NULL OR v_status <> c_active_status THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;
 
  
  BEGIN
    SELECT course_code INTO v_code
    FROM   courses
    WHERE  course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
  END;
 

  -- R2
  SELECT COUNT(*) INTO v_count
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    course_id  = p_course_id;

  
  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;
 
  -- R3 (course capacity)
  v_seats := fn_seats_left(p_course_id);
  IF v_seats <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;
 
  -- R4: first digit of the number in the code (e.g. CS501 -> 5)
  IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = c_advanced_lvl
     AND NVL(v_gpa, 0) < c_min_gpa THEN
    RETURN 'GPA TOO LOW';
  END IF;
 
  RETURN 'OK';
END fn_can_enroll;
/
 


 -- ------------------------------------------------------------
-- Proof that each function works inside SQL (real rows)
-- ------------------------------------------------------------
SELECT enrollment_id, score, fn_letter_grade(score) AS letter
FROM   enrollments
FETCH FIRST 10 ROWS ONLY;
 
SELECT student_id, fn_student_name(student_id) AS student_name
FROM   students
FETCH FIRST 10 ROWS ONLY;
 
SELECT course_id, course_code, max_students, fn_seats_left(course_id) AS seats_left
FROM   courses;
 
SELECT student_id, fn_student_average(student_id) AS avg_score
FROM   students
FETCH FIRST 10 ROWS ONLY;
 
SELECT enrollment_id, student_id, course_id,
       fn_can_enroll(student_id, course_id) AS can_enroll
FROM   enrollments
FETCH FIRST 10 ROWS ONLY;