-- =========================================================
-- Assignment 4: Registrar Module
-- Script  : 02_functions.sql (Phase 1: helper functions)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- =========================================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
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
-- Proof: fn_letter_grade used inside SQL on real rows
SELECT enrollment_id, student_id, score,
       grade                  AS stored_grade,
       fn_letter_grade(score) AS computed_grade
FROM   enrollments
ORDER  BY score DESC NULLS LAST;


-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 ('First Last'), or 'Unknown student'
--           when the ID does not exist
-- Rules   : none (helper used by R8 messages)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
    v_name VARCHAR2(101);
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
-- Proof: fn_student_name used inside SQL (includes a student ID that does not exist)
SELECT student_id, fn_student_name(student_id) AS student_name
FROM   students
WHERE  student_id IN (1001, 1010, 1049)
UNION ALL
SELECT 9999, fn_student_name(9999) FROM dual;


-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : number of free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments),
--           or NULL if the course does not exist
-- Rules   : R3
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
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
-- Proof: fn_seats_left used inside SQL (includes a course ID that does not exist)
SELECT course_id, course_code, max_students,
       fn_seats_left(course_id) AS seats_left
FROM   courses
UNION ALL
SELECT 999, 'NO COURSE', NULL, fn_seats_left(999) FROM dual
ORDER BY 1;


-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (average rounded to 2 decimals),
--           or NULL if the student has no graded course
-- Rules   : R7 (used by pr_recalculate_gpa)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_avg NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO   v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    RETURN v_avg;
END fn_student_average;
/
-- Proof: fn_student_average used inside SQL
-- (1001 and 1010 have graded scores; 9999 does not exist, so it returns NULL)
SELECT student_id,
       fn_student_name(student_id)    AS student_name,
       fn_student_average(student_id) AS avg_score
FROM   students
WHERE  student_id IN (1001, 1003, 1010)
UNION ALL
SELECT 9999, fn_student_name(9999), fn_student_average(9999) FROM dual;


-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK' or the first failing rule, checked in
--           this order: 'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED',
--           'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
BEGIN
    -- Student must exist
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- R1: student must be Active
    IF NVL(v_status, 'None') <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Course must exist
    BEGIN
        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- R2: no double enrollment
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3: seats must be available (reuse fn_seats_left)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- R4: 500-level courses need GPA >= 3.0
    IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = '5'
       AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/
-- Proof: fn_can_enroll used inside SQL on the Phase 4 requests
-- (1049 is only Suspended and course 115 is only small during the Phase 4 test,
--  so here those two cases are expected to give OK)
SELECT req.student_id,
       req.course_id,
       fn_can_enroll(req.student_id, req.course_id) AS result
FROM  (SELECT 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
       SELECT 1001, 101 FROM dual UNION ALL
       SELECT 1016, 110 FROM dual UNION ALL
       SELECT 1049, 104 FROM dual UNION ALL
       SELECT 1020, 115 FROM dual UNION ALL
       SELECT 9999, 101 FROM dual UNION ALL
       SELECT 1030, 999 FROM dual) req;