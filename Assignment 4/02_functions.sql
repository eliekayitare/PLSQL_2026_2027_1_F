-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================



CREATE OR REPLACE FUNCTION fn_letter_grade(
    p_score IN NUMBER
)
RETURN VARCHAR2
IS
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
END;
/

/* PHASE 1 - QUESTION 1: Test fn_letter_grade */

SELECT
SCORE,
 fn_letter_grade(SCORE) AS LETTER_GRADE
FROM ENROLLMENTS
WHERE SCORE IS NOT NULL;



--2. ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (full name), or 'Unknown student'
-- Rules   : None (lookup function)
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_name(
 p_student_id IN STUDENTS.STUDENT_ID%TYPE
)
RETURN VARCHAR2
IS
v_name VARCHAR2(101);
BEGIN
SELECT FIRST_NAME || ' ' || LAST_NAME
INTO v_name
 FROM STUDENTS
WHERE STUDENT_ID = p_student_id;
RETURN v_name;
EXCEPTION
WHEN NO_DATA_FOUND THEN
 RETURN 'Unknown student';
END;
/

/* PHASE 1 - QUESTION 2: Test fn_student_name */

SELECT
    STUDENT_ID,
    fn_student_name(STUDENT_ID) AS STUDENT_NAME
FROM STUDENTS;

/* Q3: 


-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : calculates the remaining seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (seats left), or NULL if course does not exist
-- Rules   : R3
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================


 CREATE OR REPLACE FUNCTION fn_seats_left(
    p_course_id IN COURSES.COURSE_ID%TYPE
)
RETURN NUMBER
IS
    v_max_students COURSES.MAX_STUDENTS%TYPE;
    v_active NUMBER;
BEGIN
    SELECT MAX_STUDENTS
    INTO v_max_students
    FROM COURSES
    WHERE COURSE_ID = p_course_id;

    SELECT COUNT(*)
    INTO v_active
    FROM ENROLLMENTS
    WHERE COURSE_ID = p_course_id
    AND STATUS = 'Active';

    RETURN v_max_students - v_active;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/
-- Q3 Test: Available seats

SELECT COURSE_ID, COURSE_CODE,
       FN_SEATS_LEFT(COURSE_ID) AS SEATS_LEFT
FROM COURSES;


/* Q4: fn_student_average |
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : calculates the average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (average rounded to 2 decimal places), or NULL
-- Rules   : R7
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average(
 p_student_id IN STUDENTS.STUDENT_ID%TYPE
)
RETURN NUMBER
IS
 v_average NUMBER;
BEGIN
SELECT ROUND(AVG(SCORE), 2)
INTO v_average
FROM ENROLLMENTS
WHERE STUDENT_ID = p_student_id
AND SCORE IS NOT NULL;

RETURN v_average;
END;
/

SELECT STUDENT_ID,
       FN_STUDENT_AVERAGE(STUDENT_ID) AS AVERAGE_SCORE
FROM STUDENTS;


/* Q5: fn_can_enroll 

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student is eligible to enroll
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('OK' or the first failed rule)
-- Rules   : R1, R2, R3, R4
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

CREATE OR REPLACE FUNCTION fn_can_enroll(
 p_student_id IN STUDENTS.STUDENT_ID%TYPE,
 p_course_id IN COURSES.COURSE_ID%TYPE
)
RETURN VARCHAR2
IS
v_status STUDENTS.STATUS%TYPE;
 v_gpa STUDENTS.GPA%TYPE;
 v_course_code COURSES.COURSE_CODE%TYPE;
 v_count NUMBER;
BEGIN
 BEGIN
SELECT STATUS, GPA
INTO v_status, v_gpa
FROM STUDENTS
WHERE STUDENT_ID = p_student_id;
EXCEPTION
 WHEN NO_DATA_FOUND THEN
  RETURN 'STUDENT NOT FOUND';
 END;
IF v_status <> 'Active' THEN
     RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
SELECT COURSE_CODE
INTO v_course_code
FROM COURSES
WHERE COURSE_ID = p_course_id;
EXCEPTION
 WHEN NO_DATA_FOUND THEN
RETURN 'COURSE NOT FOUND';
 END;

 SELECT COUNT(*)
 INTO v_count
FROM ENROLLMENTS
WHERE STUDENT_ID = p_student_id
AND COURSE_ID = p_course_id;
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
END;
/


/* Test all helper functions */
SELECT COURSE_CODE, FN_SEATS_LEFT(COURSE_ID) AS SEATS_LEFT
FROM COURSES;

SELECT STUDENT_ID, FN_STUDENT_NAME(STUDENT_ID) AS STUDENT_NAME
FROM STUDENTS;

SELECT STUDENT_ID, FN_STUDENT_AVERAGE(STUDENT_ID) AS AVERAGE_SCORE
FROM STUDENTS;

SELECT STUDENT_ID, FN_CAN_ENROLL(STUDENT_ID, 101) AS ENROLL_STATUS
FROM STUDENTS;

SELECT ENROLLMENT_ID, FN_LETTER_GRADE(SCORE) AS LETTER_GRADE
FROM ENROLLMENTS;

/* Phase 1: Test all five functions */

SELECT
 s.student_id,
 fn_student_name(s.student_id) AS student_name,
fn_student_average(s.student_id) AS average_score,
 c.course_code,
fn_seats_left(c.course_id) AS seats_left,
fn_can_enroll(s.student_id, c.course_id) AS can_enroll,
fn_letter_grade(e.score) AS letter_grade
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
JOIN courses c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
AND ROWNUM = 1;
