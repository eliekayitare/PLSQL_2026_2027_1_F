
-- File    : 02_functions.sql
-- Phase   : 1 - Helper functions
-- Author  : Ineza Ange Promise| ID: 29803
-- Course  : INSY 8311 - Database Development with PL/SQL

-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6, R9
-- Author  : Ineza Ange Promise | ID: 29803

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


-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' if the ID does not exist
-- Author  : Ineza Ange Promise | ID: 29803

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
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
END fn_student_name;
/
===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still available in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments),
--           or NULL if the course does not exist
-- Rules   : R3, R9
-- Author  : Ineza Ange Promise| ID: 29803
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
BEGIN
    -- Raises NO_DATA_FOUND if the course does not exist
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
-- Returns : NUMBER (2 decimal places), or NULL if nothing is graded
-- Rules   : R7 (the average used for the GPA), R9
-- Author  : Ineza Ange Promise | ID: 29803
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    -- AVG returns NULL when there are no graded rows
    SELECT ROUND(AVG(score), 2)
    INTO   v_average
    FROM   enrollments
     WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    RETURN v_average;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', or the first rule that fails:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Ineza Ange Promise | ID: 29803
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count       NUMBER;
BEGIN
    -- Check 1: the student must exist
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- Check 2 (R1): the student must be Active
    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check 3: the course must exist
    BEGIN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check 4 (R2): no second enrollment in the same course
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Check 5 (R3): the course must have a free seat (reuses fn_seats_left)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check 6 (R4): 500-level courses need a GPA of at least 3.0
    -- REGEXP_SUBSTR returns the first digit in the course code (CS501 -> 5)
    IF REGEXP_SUBSTR(v_course_code, '[0-9]') = '5' AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- ------------------------------------------------------------
-- Proof: one SELECT that calls all five functions on real rows
-- (the first 10 students checked against course CS501)
-- ------------------------------------------------------------
SELECT s.student_id,
       fn_student_name(s.student_id)                        AS student_name,
       fn_student_average(s.student_id)                     AS average_score,
       fn_letter_grade(fn_student_average(s.student_id))    AS average_letter,
       c.course_code,
       fn_seats_left(c.course_id)                           AS seats_left,
       fn_can_enroll(s.student_id, c.course_id)             AS can_enroll
FROM   students s
       CROSS JOIN courses c
WHERE  c.course_code = 'CS501'
AND    s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- Extra check: the special cases (NULL score, unknown IDs)
SELECT fn_letter_grade(NULL)      AS null_score,
       fn_student_name(9999)      AS unknown_student,
       fn_seats_left(999)         AS unknown_course,
       fn_can_enroll(9999, 101)   AS no_student,
       fn_can_enroll(1001, 999)   AS no_course
FROM   dual;