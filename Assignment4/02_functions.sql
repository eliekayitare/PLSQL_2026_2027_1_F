SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET TAB OFF

COLUMN student_name FORMAT A20
COLUMN sample_letter_grade FORMAT A4
COLUMN enrollment_check FORMAT A18

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2 IS
BEGIN
  RETURN CASE
           WHEN p_score IS NULL THEN NULL
           WHEN p_score >= 90 THEN 'A'
           WHEN p_score >= 80 THEN 'B'
           WHEN p_score >= 70 THEN 'C'
           WHEN p_score >= 60 THEN 'D'
           ELSE 'F'
         END;
END;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns a student's first and last name
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' when the ID does not exist
-- Rules   : none
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
  v_name VARCHAR2(120);
BEGIN
  SELECT first_name || ' ' || last_name
  INTO   v_name
  FROM   students
  WHERE  student_id = p_student_id;

  RETURN v_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown student';
END;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : returns the number of free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, or NULL when the course does not exist
-- Rules   : R3
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
  v_seats NUMBER;
BEGIN
  SELECT c.max_students - COUNT(e.enrollment_id)
  INTO   v_seats
  FROM   courses c
  LEFT   JOIN enrollments e
         ON e.course_id = c.course_id
        AND e.status = 'Active'
  WHERE  c.course_id = p_course_id
  GROUP  BY c.max_students;

  RETURN v_seats;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : returns the average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER with two decimal places, or NULL when nothing is graded
-- Rules   : R7
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER IS
  v_average NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
  INTO   v_average
  FROM   enrollments
  WHERE  student_id = p_student_id
    AND  score IS NOT NULL;

  RETURN v_average;
END;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2, 'OK' or the first business rule that fails
-- Rules   : R1, R2, R3, R4
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
  v_status   students.status%TYPE;
  v_gpa      students.gpa%TYPE;
  v_code     courses.course_code%TYPE;
  v_enrolled PLS_INTEGER;
BEGIN
  BEGIN
    SELECT status, gpa
    INTO   v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;

  IF v_status IS NULL OR v_status <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  BEGIN
    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  SELECT COUNT(*)
  INTO   v_enrolled
  FROM   enrollments
  WHERE  student_id = p_student_id
    AND  course_id = p_course_id;

  IF v_enrolled > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  IF fn_seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = '5'
     AND NVL(v_gpa, 0) < 3 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END;
/

SELECT s.student_id,
       fn_student_name(s.student_id) AS student_name,
       s.gpa,
       fn_student_average(s.student_id) AS average_score,
       (SELECT fn_letter_grade(e.score)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
          AND  e.score IS NOT NULL
          AND  ROWNUM = 1) AS sample_letter_grade,
       fn_can_enroll(s.student_id, c.course_id) AS enrollment_check,
       fn_seats_left(c.course_id) AS seats_left
FROM   students s
CROSS  JOIN (SELECT MIN(course_id) AS course_id FROM courses) c
ORDER  BY s.student_id;
