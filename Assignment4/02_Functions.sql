--Phase 1
-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules : R6
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2
IS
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
-- Purpose : returns names or says the person doesn't exist if there is no id
-- Params : p_student_id IN NUMBER
-- Returns :First and last name or 'Unknown student' when data not found
-- Rules : R9
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN NUMBER)
RETURN VARCHAR2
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

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : returns the available seat or null if it is an invalid input
-- Params : p_course_id IN NUMBER
-- Returns :number of seats remaining
-- Rules : R3
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN NUMBER)
RETURN NUMBER
IS
  v_max    NUMBER;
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

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : returns the average and NULLs if it is not graded
-- Params : p_student_id IN NUMBER
-- Returns :average of the student
-- Rules : R7
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN NUMBER)
RETURN NUMBER
IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)   
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id;
  RETURN v_avg;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : says okay if student can enroll or other options if student still has issues.
-- Params :  p_student_id IN NUMBER, p_course_id  IN NUMBER
-- Returns :varchar(200)
-- Rules : R1,R2,R3,R4
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================


CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN NUMBER,
  p_course_id  IN NUMBER
) RETURN VARCHAR2
IS
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_course_code courses.course_code%TYPE;
  v_enrolled    NUMBER;
  v_seats       NUMBER;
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
  IF v_status <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;
  BEGIN
    SELECT course_code
    INTO   v_course_code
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
  AND    course_id  = p_course_id;

  IF v_enrolled > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;
  v_seats := fn_seats_left(p_course_id);
  IF v_seats <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;
  IF REGEXP_SUBSTR(v_course_code, '[0-9]') = '5'
     AND (v_gpa IS NULL OR v_gpa < 3.0) THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- The querry to prove that these functions work.
SELECT s.student_id                              AS id,
       fn_student_name(s.student_id)             AS name,
       fn_student_average(s.student_id)          AS avg_sc,
       fn_letter_grade(fn_student_average(s.student_id)) AS grade,
       c.course_code                             AS course,
       fn_seats_left(c.course_id)                AS seats,
       fn_can_enroll(s.student_id, c.course_id)  AS can_enroll
FROM  (SELECT * FROM students WHERE ROWNUM <= 3) s
CROSS JOIN
      (SELECT * FROM courses  WHERE ROWNUM <= 3) c;