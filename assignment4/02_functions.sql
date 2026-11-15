-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6,R9
-- Author  : uwera justine | ID: 28866
-- ===========================================

CREATE OR REPLACE FUNCTION fn_letter_grade (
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
-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the full name of a student
-- Params  : p_student_id IN STUDENTS.STUDENT_ID%TYPE
-- Returns : VARCHAR2 (full name or Unknown student)
-- Rules   : R9S
-- Author  : uwera justine  | ID: 28866
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_student_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_student_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_student_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/
-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : calculates the remaining seats in a course
-- Params  : p_course_id IN COURSES.COURSE_ID%TYPE
-- Returns : NUMBER (remaining seats), or NULL if course not found
-- Rules   : R3,R9
-- Author  : Uwera Justine | ID: 28866
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_seats_left NUMBER;
BEGIN
    SELECT
        c.max_students -
        (
            SELECT COUNT(*)
            FROM enrollments e
            WHERE e.course_id = c.course_id
            AND e.status = 'Active'
        )
    INTO v_seats_left
    FROM courses c
    WHERE c.course_id = p_course_id;
    RETURN v_seats_left;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : calculates the average of a student's graded scores
-- Params  : p_student_id IN STUDENTS.STUDENT_ID%TYPE
-- Returns : NUMBER (average rounded to 2 decimal places), or NULL
-- Rules   : R7,R9
-- Author  : Uwera Justine | ID: 28866
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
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
-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student can enroll in a course
-- Params  : p_student_id IN STUDENTS.STUDENT_ID%TYPE,
--           p_course_id IN COURSES.COURSE_ID%TYPE
-- Returns : VARCHAR2 ('OK' or first failed enrollment rule)
-- Rules   : R1, R2, R3, R4,R9
-- Author  : Uwera Justine| ID: 28866
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_status       students.status%TYPE;
    v_gpa          students.gpa%TYPE;
    v_course_code  courses.course_code%TYPE;
    v_count        NUMBER;
BEGIN
    -- 1. Check whether student exists and get status & GPA
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- 2. Check student status (R1)
    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. Check whether course exists and get course_code
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. Check duplicate enrollment (R2)
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- 5. Check course capacity (R3)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. Check GPA requirement for 500-level courses (R4)
    IF SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1) = '5'
       AND v_gpa < 3.0
    THEN
        RETURN 'GPA TOO LOW';
    END IF;

    -- All enrollment rules passed
    RETURN 'OK';
END fn_can_enroll;
/
-- ===========================================
-- PHASE 1: TEST ALL FIVE FUNCTIONS
-- Purpose : verifies that all helper functions work in SQL
-- ===========================================

SELECT
    fn_letter_grade(
        (SELECT score
         FROM enrollments
         WHERE score IS NOT NULL
         AND ROWNUM = 1)
    ) AS letter_grade,

    fn_student_name(
        (SELECT student_id
         FROM students
         WHERE ROWNUM = 1)
    ) AS student_name,

    fn_seats_left(
        (SELECT course_id
         FROM courses
         WHERE ROWNUM = 1)
    ) AS seats_left,

    fn_student_average(
        (SELECT student_id
         FROM enrollments
         WHERE score IS NOT NULL
         AND ROWNUM = 1)
    ) AS student_average,

    fn_can_enroll(
        (SELECT student_id
         FROM students
         WHERE ROWNUM = 1),

        (SELECT course_id
         FROM courses
         WHERE ROWNUM = 1)
    ) AS enrollment_check

FROM dual;
--checking if all functions  compiled successfully
SELECT
    object_name,
    object_type,
    status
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