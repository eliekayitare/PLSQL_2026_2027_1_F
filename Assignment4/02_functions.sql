-- ============================================================
-- 02_functions.sql   (Phase 1: Helper functions)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- Rule R9 : no COMMIT / ROLLBACK. These functions only READ data,
--           so they can be called from SELECT statements.
-- ============================================================
SET SERVEROUTPUT ON;

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2
IS
BEGIN
  -- A CASE with a NULL score would fall into ELSE and wrongly give 'F',
  -- so NULL is handled first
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

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the full name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the ID does not exist
-- Rules   : (none; helper for messages)
-- Author  : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
  v_name VARCHAR2(100);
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

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - number of Active enrollments,
--           or NULL if the course does not exist
-- Rules   : R3
-- Author  : MUNEZERO SANDRA | ID: 28759
-- ===========================================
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
  AND    status    = 'Active';

  RETURN v_max - v_active;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;                           
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, or NULL if nothing is graded
-- Rules   : R7 (used by pr_recalculate_gpa)
-- Author  : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
  v_avg NUMBER;
BEGIN
  -- AVG ignores NULL scores by itself; the IS NOT NULL filter just makes that explicit.
  -- AVG over zero rows returns NULL (it does not raise NO_DATA_FOUND), which is
  -- exactly the value we want to return when nothing is graded.
  SELECT ROUND(AVG(score), 2)
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    score IS NOT NULL;

  RETURN v_avg;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK' or the FIRST failing rule, checked in this order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
  c_min_gpa_500   CONSTANT NUMBER      := 3.0;  
  c_restricted_lv CONSTANT VARCHAR2(1) := '5';  
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_course_code courses.course_code%TYPE;
  v_level       VARCHAR2(1);
  v_count       NUMBER;
BEGIN
  -- 1) Does the student exist?  (and fetch status + GPA for later checks)
  BEGIN
    SELECT status, gpa
    INTO   v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;
  

  -- 2) R1: only Active students (NVL so a NULL status also fails)
  IF NVL(v_status, 'none') <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  -- 3) Does the course exist?  (and fetch its code)
  BEGIN
    SELECT course_code
    INTO   v_course_code
    FROM   courses
    WHERE  course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  -- 4) R2: already enrolled?  Any status counts, because UNIQUE(student_id, course_id)
  --    would block a second row whatever the first row's status is.
  SELECT COUNT(*)
  INTO   v_count
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    course_id  = p_course_id;

  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  -- 5) R3: any seat left?  Reuse fn_seats_left instead of repeating its query.
  IF NVL(fn_seats_left(p_course_id), 0) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  -- 6) R4: 500-level course needs GPA >= 3.0.
  --    REGEXP_SUBSTR takes the number inside the code ('CS501' -> '501'),
  --    SUBSTR takes its first digit ('5').
  v_level := SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1);

  IF v_level = c_restricted_lv AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- ------------------------------------------------------------
-- Compile check: every row must say VALID
-- ------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL')
ORDER  BY object_name;

-- ------------------------------------------------------------
-- PROOF THAT THE FUNCTIONS WORK INSIDE SQL (on real rows)
-- ------------------------------------------------------------
SELECT enrollment_id, score, fn_letter_grade(score) AS letter
FROM   enrollments
ORDER  BY enrollment_id;

SELECT student_id, fn_student_name(student_id) AS full_name,
       fn_student_average(student_id)          AS avg_score
FROM   students
WHERE  student_id BETWEEN 1001 AND 1010
ORDER  BY student_id;

SELECT course_code, max_students, fn_seats_left(course_id) AS seats_left
FROM   courses
ORDER  BY course_code;

SELECT 1010 AS student_id, 103 AS course_id, fn_can_enroll(1010, 103) AS answer FROM dual
UNION ALL
SELECT 1001, 101, fn_can_enroll(1001, 101) FROM dual
UNION ALL
SELECT 9999, 101, fn_can_enroll(9999, 101) FROM dual
UNION ALL
SELECT 1030, 999, fn_can_enroll(1030, 999) FROM dual;

-- Edge cases: unknown IDs and NULL
SELECT fn_student_name(9999) AS unknown_student,
       fn_seats_left(999)    AS unknown_course,
       fn_letter_grade(NULL) AS null_grade
FROM   dual;

