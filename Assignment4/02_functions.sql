-- ===========================================
-- SCRIPT  : 02_functions.sql
-- Phase   : 1 - Helper Functions (20 pts)
-- Purpose : the five read-only helpers the procedures build on
-- Rules   : R1, R2, R3, R4, R6, R7
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- None of these functions INSERT, UPDATE or DELETE, so all five
-- can be called from SQL statements as well as PL/SQL (R9).
-- fn_seats_left must exist before fn_can_enroll, which calls it.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON
SET VERIFY OFF

COLUMN student_name      FORMAT A26  HEADING 'STUDENT'
COLUMN avg_score         FORMAT 999.99 HEADING 'AVG_SCORE'
COLUMN grade_for_average FORMAT A6   HEADING 'GRADE'
COLUMN seats_left        FORMAT 9999 HEADING 'SEATS'
COLUMN can_enroll        FORMAT A18  HEADING 'CAN_ENROLL'
COLUMN score             FORMAT 999.99 HEADING 'SCORE'
COLUMN grade             FORMAT A6   HEADING 'GRADE'
COLUMN test_case         FORMAT A22  HEADING 'TEST_CASE'
COLUMN actual            FORMAT A18  HEADING 'ACTUAL'
COLUMN object_name       FORMAT A24  HEADING 'OBJECT'
COLUMN status            FORMAT A10  HEADING 'STATUS'


-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2
IS
BEGIN
    RETURN CASE
               WHEN p_score IS NULL THEN NULL
               WHEN p_score >= 90   THEN 'A'
               WHEN p_score >= 80   THEN 'B'
               WHEN p_score >= 70   THEN 'C'
               WHEN p_score >= 60   THEN 'D'
               ELSE                      'F'
           END;
END fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns a student's full name for messages
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' when the ID is not found
-- Rules   : none
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2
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
-- Purpose : how many Active seats a course still has
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, or NULL when the course does not exist
-- Rules   : R3 (the count behind it)
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
RETURN NUMBER
IS
    v_seats NUMBER;
BEGIN
    SELECT c.max_students
           - (SELECT COUNT(*)
              FROM   enrollments e
              WHERE  e.course_id = c.course_id
              AND    UPPER(e.status) = 'ACTIVE')
    INTO   v_seats
    FROM   courses c
    WHERE  c.course_id = p_course_id;

    RETURN v_seats;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, or NULL when nothing is graded
-- Rules   : R7 (the average behind it)
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE)
RETURN NUMBER
IS
    v_avg NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO   v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    RETURN v_avg;   -- AVG over no rows is NULL, so this is NULL when nothing is graded
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : decides whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : 'OK' or the first failing rule, checked in this order:
--           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
--           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- Rules   : R1, R2, R3 (via fn_seats_left), R4
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (p_student_id IN students.student_id%TYPE,
                                          p_course_id  IN courses.course_id%TYPE)
RETURN VARCHAR2
IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_first_digit CHAR(1);
    v_enrolled    NUMBER;
BEGIN
    -- 1. student must exist
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- 2. R1: only Active students, NULL status is not Active
    IF NVL(UPPER(v_status), 'X') <> 'ACTIVE' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. course must exist
    BEGIN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. R2: any enrollment row counts, not only Active ones
    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_enrolled > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- 5. R3: reuse fn_seats_left instead of counting again
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. R4: 500-level = first digit in the course code is 5
    v_first_digit := REGEXP_SUBSTR(v_course_code, '[0-9]');
    IF v_first_digit = '5' AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/


-- ---------------------------------------------------------------
-- 1.6  Proof: all five functions work inside SQL
-- ---------------------------------------------------------------

-- Every function called on real rows in one statement.

SELECT s.student_id,
       fn_student_name(s.student_id)                    AS student_name,
       fn_student_average(s.student_id)                 AS avg_score,
       fn_letter_grade(fn_student_average(s.student_id)) AS grade_for_average,
       fn_seats_left(c.course_id)                       AS seats_left,
       fn_can_enroll(s.student_id, c.course_id)         AS can_enroll
FROM   students s
       CROSS JOIN (SELECT course_id
                   FROM   courses
                   WHERE  course_code = 'CS101') c
WHERE  s.student_id IN (1001, 1010, 1050)
ORDER  BY s.student_id;

-- R6 boundaries, including the NULL case.

SELECT 95   AS score, fn_letter_grade(95)   AS grade FROM dual
UNION ALL
SELECT 90,   fn_letter_grade(90)   FROM dual
UNION ALL
SELECT 89.5, fn_letter_grade(89.5) FROM dual
UNION ALL
SELECT 80,   fn_letter_grade(80)   FROM dual
UNION ALL
SELECT 70,   fn_letter_grade(70)   FROM dual
UNION ALL
SELECT 60,   fn_letter_grade(60)   FROM dual
UNION ALL
SELECT 59.5, fn_letter_grade(59.5) FROM dual
UNION ALL
SELECT NULL, fn_letter_grade(NULL) FROM dual;

-- Three of the six fn_can_enroll outcomes that the current data
-- can produce. STUDENT NOT ACTIVE, COURSE FULL and GPA TOO LOW
-- need data changes, so they are proved in Phase 4.

SELECT 'STUDENT NOT FOUND' AS test_case, fn_can_enroll(9999, 101) AS actual FROM dual
UNION ALL
SELECT 'COURSE NOT FOUND', fn_can_enroll(1001, 999) FROM dual
UNION ALL
SELECT 'ALREADY ENROLLED', fn_can_enroll(e.student_id, e.course_id)
FROM   enrollments e
WHERE  ROWNUM = 1;

-- All five must report VALID.
SELECT object_name, status
FROM   user_objects
WHERE  object_type = 'FUNCTION'
AND    object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL')
ORDER  BY object_name;
