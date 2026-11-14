-- =============================================================================
-- SCRIPT  : 02_functions.sql
-- PURPOSE : Phase 1 - Registrar Module Helper Functions
-- RULES   : R1, R2, R3, R4, R6, R7, R9
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

-- =============================================================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a numeric score to its letter grade equivalent
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A, B, C, D, F, or NULL)
-- Rules   : R6, R9
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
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

-- =============================================================================
-- FUNCTION: fn_student_name
-- Purpose : Retrieves full student name or 'Unknown student' if missing
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2
-- Rules   : R9
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN STUDENTS.student_id%TYPE
) RETURN VARCHAR2 IS
    v_full_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_full_name
    FROM STUDENTS
    WHERE student_id = p_student_id;
    
    RETURN v_full_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/

-- =============================================================================
-- FUNCTION: fn_seats_left
-- Purpose : Calculates available active seats for a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (Seats remaining, or NULL if course not found)
-- Rules   : R3, R9
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN COURSES.course_id%TYPE
) RETURN NUMBER IS
    v_max_students COURSES.max_students%TYPE;
    v_active_cnt   NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM COURSES
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_cnt
    FROM ENROLLMENTS
    WHERE course_id = p_course_id 
      AND status = 'Active';

    RETURN (v_max_students - v_active_cnt);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/

-- =============================================================================
-- FUNCTION: fn_student_average
-- Purpose : Computes average of graded scores rounded to 2 decimal places
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (Average score or NULL if no graded courses)
-- Rules   : R7, R9
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN STUDENTS.student_id%TYPE
) RETURN NUMBER IS
    v_avg NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_avg
    FROM ENROLLMENTS
    WHERE student_id = p_student_id 
      AND score IS NOT NULL;

    RETURN v_avg;
END fn_student_average;
/

-- =============================================================================
-- FUNCTION: fn_can_enroll
-- Purpose : Validates enrollment against business rules R1-R4
-- Params  : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('OK' or specific rejection reason string)
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN STUDENTS.student_id%TYPE,
    p_course_id  IN COURSES.course_id%TYPE
) RETURN VARCHAR2 IS
    v_status       STUDENTS.status%TYPE;
    v_gpa          STUDENTS.gpa%TYPE;
    v_course_code  COURSES.course_code%TYPE;
    v_already_cnt  NUMBER;
    v_seats        NUMBER;
BEGIN
    -- Check Student Existence & Status (R1)
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM STUDENTS
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check Course Existence
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM COURSES
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check Duplicate Enrollment (R2)
    SELECT COUNT(*)
    INTO v_already_cnt
    FROM ENROLLMENTS
    WHERE student_id = p_student_id 
      AND course_id = p_course_id;

    IF v_already_cnt > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Check Capacity via fn_seats_left (R3)
    v_seats := fn_seats_left(p_course_id);
    IF v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check 500-level GPA Requirement (R4)
    IF INSTR(v_course_code, '5') = 3 OR v_course_code LIKE '%5__' THEN
        IF v_gpa < 3.0 OR v_gpa IS NULL THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- Verification SELECT Query demonstrating SQL engine compatibility
SELECT 
    s.student_id,
    fn_student_name(s.student_id) AS student_name,
    c.course_code,
    fn_seats_left(c.course_id) AS seats_remaining,
    fn_student_average(s.student_id) AS avg_score,
    fn_letter_grade(fn_student_average(s.student_id)) AS letter_grade,
    fn_can_enroll(s.student_id, c.course_id) AS eligibility
FROM STUDENTS s
CROSS JOIN COURSES c
WHERE ROWNUM <= 5;
