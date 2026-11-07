-- ============================================================
-- SCRIPT : 02_functions.sql  (Phase 1)
-- Author : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- None of these functions changes data (usable from SQL).
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 220
SET PAGESIZE 100

-- ============================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2
IS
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
-- Returns : VARCHAR2 'First Last', or 'Unknown student'
-- Rules   : (none)
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
  v_name VARCHAR2(200);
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
-- Returns : NUMBER (max_students - Active enrollments),
--           NULL if the course does not exist
-- Rules   : R3
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
  v_max    courses.max_students%TYPE;
  v_active NUMBER;
BEGIN
  SELECT max_students
  INTO   v_max
  FROM   courses
  WHERE  course_id = p_course_id;

  SELECT COUNT(*)
  INTO   v_active
  FROM   enrollments
  WHERE  course_id = p_course_id
  AND    status = 'Active';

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
-- Returns : NUMBER rounded to 2 decimals, NULL if nothing graded
-- Rules   : R7 (input of the GPA calculation)
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)       -- AVG ignores NULLs; NULL if no rows
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/

-- ============================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule, in order:
--           'STUDENT NOT FOUND','STUDENT NOT ACTIVE','COURSE NOT FOUND',
--           'ALREADY ENROLLED','COURSE FULL','GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
  c_min_gpa_500  CONSTANT NUMBER := 3.0;   -- R4
  c_level_digit  CONSTANT NUMBER := 5;     -- R4: 500-level courses
  v_status  students.status%TYPE;
  v_gpa     students.gpa%TYPE;
  v_code    courses.course_code%TYPE;
  v_count   NUMBER;
BEGIN
  -- student exists?
  BEGIN
    SELECT status, gpa
    INTO   v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;

  -- R1
  IF NVL(v_status, 'x') <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  -- course exists?
  BEGIN
    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  -- R2
  SELECT COUNT(*)
  INTO   v_count
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    course_id  = p_course_id;
  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  -- R3
  IF fn_seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  -- R4: first digit found in the course code (CS501 -> 5)
  IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]')) = c_level_digit
     AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- ------------------------------------------------------------
-- Proof that the functions work inside SQL
-- ------------------------------------------------------------
SELECT course_code, course_name, fn_seats_left(course_id) AS seats_left
FROM   courses
ORDER  BY course_code;

SELECT student_id,
       fn_student_name(student_id)    AS student_name,
       gpa,
       fn_student_average(student_id) AS avg_score
FROM   students
ORDER  BY student_id;

SELECT enrollment_id, score, fn_letter_grade(score) AS letter_grade
FROM   enrollments
WHERE  score IS NOT NULL
ORDER  BY enrollment_id;

SELECT fn_student_name(9999) AS unknown_student,
       fn_letter_grade(NULL) AS null_grade,
       fn_seats_left(999)    AS missing_course
FROM   dual;

SELECT s.student_id, c.course_id, c.course_code,
       fn_can_enroll(s.student_id, c.course_id) AS can_enroll
FROM   students s
       CROSS JOIN courses c
WHERE  s.student_id IN (1001, 1010, 1016, 1049)
AND    c.course_id  IN (101, 103, 110, 115)
ORDER  BY s.student_id, c.course_id;
