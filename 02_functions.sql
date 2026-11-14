-- ===========================================
-- PHASE 1: HELPER FUNCTIONS
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================

SET SERVEROUTPUT ON;

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2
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
-- Purpose : Returns a student's first and last name
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : Full name, or 'Unknown student' if absent
-- Rules   : None
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
    v_full_name VARCHAR2(200);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_full_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_full_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : Calculates the number of available seats
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : max_students minus Active enrollments; NULL if course absent
-- Rules   : R3
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
    v_max_students courses.max_students%TYPE;
    v_active_count NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_max_students - v_active_count;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : Calculates the average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : Average score rounded to 2 decimals, or NULL if ungraded
-- Rules   : R7
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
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
-- Purpose : Checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 status ('OK' or first failed rule)
-- Rules   : R1, R2, R3, R4
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count NUMBER;
BEGIN
    -- Check the student first, as required by the assignment's rule order.
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check that the course exists.
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Prevent duplicate enrollment.
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Enforce capacity by reusing fn_seats_left.
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 500-level course codes require GPA of at least 3.0.
    IF REGEXP_LIKE(v_course_code, '^[A-Za-z]+5')
       AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END;
/

-- ===========================================
-- TEST: CALL EACH FUNCTION FROM SQL
-- Purpose: Demonstrates that the functions work in SELECT statements
-- ===========================================
SELECT fn_letter_grade(87.3) AS letter_grade FROM dual;

SELECT student_id,
       fn_student_name(student_id) AS student_name,
       fn_student_average(student_id) AS average_score
FROM students
WHERE ROWNUM <= 5;

SELECT course_id,
       course_code,
       fn_seats_left(course_id) AS seats_left
FROM courses;

SELECT student_id,
       fn_can_enroll(student_id, 101) AS enrollment_check
FROM students
WHERE ROWNUM <= 5;
