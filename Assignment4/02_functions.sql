 -- ============================================================================
-- SCRIPT  : 02_functions.sql
-- PURPOSE : Phase 1 - Helper Functions for the AUCA Registrar Module
-- MODULE  : AUCA Registrar Module
-- RULES   : R1, R2, R3, R4, R6, R9
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. FUNCTION: fn_letter_grade
-- ----------------------------------------------------------------------------
-- ============================================================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a numeric score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_letter_grade(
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
END fn_letter_grade;
/

-- ----------------------------------------------------------------------------
-- 2. FUNCTION: fn_student_name
-- ----------------------------------------------------------------------------
-- ============================================================================
-- FUNCTION: fn_student_name
-- Purpose : Looks up a student's full name by ID
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (first_name || ' ' || last_name), or 'Unknown student'
-- Rules   : None
-- Author  : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_student_name(
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
    v_full_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_full_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_full_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/

-- ----------------------------------------------------------------------------
-- 3. FUNCTION: fn_seats_left
-- ----------------------------------------------------------------------------
-- ============================================================================
-- FUNCTION: fn_seats_left
-- Purpose : Computes available seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments), or NULL if not found
-- Rules   : R3
-- Author  : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_seats_left(
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
    v_max_students courses.max_students%TYPE;
    v_active_count NUMBER;
BEGIN
    -- Throws NO_DATA_FOUND if the course does not exist
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN (v_max_students - v_active_count);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/

-- ----------------------------------------------------------------------------
-- 4. FUNCTION: fn_student_average
-- ----------------------------------------------------------------------------
-- ============================================================================
-- FUNCTION: fn_student_average
-- Purpose : Calculates average score of a student across graded courses
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimal places), or NULL if no graded courses exist
-- Rules   : R7 (support helper)
-- Author  : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_student_average(
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_avg NUMBER;
BEGIN
    -- Verify student exists first
    DECLARE
        v_dummy NUMBER;
    BEGIN
        SELECT 1 INTO v_dummy FROM students WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END;

    SELECT ROUND(AVG(score), 2)
    INTO v_avg
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_avg; -- NULL if student has zero graded courses
END fn_student_average;
/

-- ----------------------------------------------------------------------------
-- 5. FUNCTION: fn_can_enroll
-- ----------------------------------------------------------------------------
-- ============================================================================
-- FUNCTION: fn_can_enroll
-- Purpose : Validates eligibility of a student enrolling into a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('OK' or specific rejection reason string)
-- Rules   : R1, R2, R3, R4
-- Author  : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_can_enroll(
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_status       students.status%TYPE;
    v_gpa          students.gpa%TYPE;
    v_course_code  courses.course_code%TYPE;
    v_enrolled_cnt NUMBER;
    v_seats        NUMBER;
BEGIN
    -- Check 1 & Check 2: Student existence and status (R1)
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status != 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check 3: Course existence
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check 4: Already enrolled (R2)
    SELECT COUNT(*)
    INTO v_enrolled_cnt
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_enrolled_cnt > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Check 5: Course full (R3 - reusing fn_seats_left)
    v_seats := fn_seats_left(p_course_id);
    IF v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check 6: 500-level GPA prerequisite (R4)
    -- 500-level course: course code contains a number starting with 5 (e.g. CS501)
    IF (REGEXP_LIKE(v_course_code, '[0-9]+') AND 
        SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1) = '5') THEN
        IF v_gpa < 3.0 OR v_gpa IS NULL THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    -- All checks passed successfully
    RETURN 'OK';
END fn_can_enroll;
/

-- ----------------------------------------------------------------------------
-- VERIFICATION QUERY: Calling all 5 functions inside a single SQL statement
-- ----------------------------------------------------------------------------
SELECT 
    e.enrollment_id,
    e.student_id,
    fn_student_name(e.student_id) AS student_name,
    e.course_id,
    c.course_code,
    fn_seats_left(e.course_id) AS seats_remaining,
    e.score,
    fn_letter_grade(e.score) AS calculated_grade,
    fn_student_average(e.student_id) AS student_gpa_avg,
    fn_can_enroll(e.student_id, 103) AS test_can_enroll_103
FROM enrollments e
JOIN courses c ON e.course_id = c.course_id
WHERE ROWNUM <= 10;

