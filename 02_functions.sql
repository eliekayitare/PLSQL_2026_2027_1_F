-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose: converts a score to a letter grade
-- Params:  p_score IN NUMBER
-- Returns: VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules:   R6
-- Author: NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
SET SERVEROUTPUT ON;
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2 IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    END IF;

    IF p_score >= 90 THEN RETURN 'A';
    ELSIF p_score >= 80 THEN RETURN 'B';
    ELSIF p_score >= 70 THEN RETURN 'C';
    ELSIF p_score >= 60 THEN RETURN 'D';
    ELSE RETURN 'F';
    END IF;
END;
/
-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose: returns first and last name of a student
-- Params: p_student_id IN students.student_id%TYPE
-- Returns: VARCHAR2, or 'Unknown student' if the ID does not exist
-- Rules   : none
-- Author: NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2 IS
    v_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
      INTO v_name
      FROM students
     WHERE student_id = p_student_id;

    RETURN v_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/
-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : max_students minus the number of Active enrollments
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, or NULL if the course does not exist
-- Rules   : R3
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
RETURN NUMBER IS
    v_max      courses.max_students%TYPE;
    v_enrolled NUMBER;
BEGIN
    SELECT max_students INTO v_max
      FROM courses WHERE course_id = p_course_id;

    SELECT COUNT(*) INTO v_enrolled
      FROM enrollments
     WHERE course_id = p_course_id
       AND status = 'Active';

    RETURN v_max - v_enrolled;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/
-- ===========================================
-- FUNCTION: fn_course_instructor
-- Purpose : returns the full name of the instructor teaching a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('First Last'), or 'Unknown instructor'
--           when the course or its instructor is not found
-- Rules   : none (helper used by pr_course_report)
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
SET SERVEROUTPUT ON;

CREATE OR REPLACE FUNCTION fn_course_instructor (p_course_id IN courses.course_id%TYPE)
RETURN VARCHAR2 IS
    v_name VARCHAR2(101);
BEGIN
    -- Join the course to its instructor in EMPLOYEES
    SELECT e.first_name || ' ' || e.last_name          -- << check name columns
      INTO v_name
      FROM courses c
      JOIN employees e
        ON e.employee_id = c.instructor_id             -- << check both ID columns
     WHERE c.course_id = p_course_id;

    RETURN v_name;
EXCEPTION
    -- Covers an unknown course and a course with no instructor assigned
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown instructor';
END;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : calculates the average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimal places; NULL if nothing is graded
-- Rules   : R7
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average
(
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
    AND score IS NOT NULL;

    RETURN v_average;
END;
/
SELECT
    student_id,
    fn_student_average(student_id) AS average_score
FROM students;

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course and
--           returns the first rule that fails
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK', 'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED', 'COURSE FULL'
--           or 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================

CREATE OR REPLACE FUNCTION fn_can_enroll
(
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN

    -- Check 1: Student exists
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- Check 2: Student must be Active (R1)
    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check 3: Course exists
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check 4: Student must not already be enrolled (R2)
    DECLARE
        v_count NUMBER;
    BEGIN
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
        AND course_id = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;
    END;

    -- Check 5: Course must have available seats (R3)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check 6: 500-level courses require GPA >= 3.0 (R4)
    IF REGEXP_LIKE(v_course_code, '^[A-Za-z]*5')
       AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    -- All checks passed
    RETURN 'OK';

END;
/




-- Test: Prove functions work inside standard SQL
SELECT course_code, 
       fn_seats_left(course_id)         AS seats_left,
       fn_course_instructor(course_id)  AS instructor,
       fn_department_name(course_id)    AS department
  FROM courses 
 WHERE ROWNUM <= 5;
 
 SELECT fn_letter_grade(95) AS score_95,
       fn_letter_grade(85) AS score_85,
       fn_letter_grade(55) AS score_55,
       fn_letter_grade(NULL) AS score_null
  FROM dual;
  
  SELECT fn_student_name(1001) AS real_student,
       fn_student_name(9999) AS fake_student
  FROM dual;
  
  -- TEST ALL FIVE FUNCTIONS



SELECT object_name, status
FROM user_objects
WHERE object_type = 'FUNCTION'
AND object_name IN (
    'FN_LETTER_GRADE',
    'FN_STUDENT_NAME',
    'FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE',
    'FN_CAN_ENROLL'
)
ORDER BY object_name;