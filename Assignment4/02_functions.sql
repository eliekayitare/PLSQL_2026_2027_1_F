SET SERVEROUTPUT ON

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

-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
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

-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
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

-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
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
-- FUNCTION: fn_can_enroll
-- Purpose : decides whether a student may enroll in a course

CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_course_code courses.course_code%TYPE;
  v_count       NUMBER;
BEGIN
  BEGIN
    SELECT status, gpa
      INTO v_status, v_gpa
      FROM students
     WHERE student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;

  IF NVL(v_status, ' ') <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  BEGIN
    SELECT course_code
      INTO v_course_code
      FROM courses
     WHERE course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  SELECT COUNT(*)
    INTO v_count
    FROM enrollments
   WHERE student_id = p_student_id
     AND course_id  = p_course_id;
  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  IF fn_seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  IF SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1) = '5'
     AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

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

SELECT fn_student_name(9999)    AS unknown_student,
       fn_seats_left(999)       AS missing_course,
       fn_can_enroll(9999, 101) AS not_found,
       fn_letter_grade(NULL)    AS null_grade
  FROM dual;
