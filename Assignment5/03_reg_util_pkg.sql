-- ===========================================
-- PACKAGE: reg_util_pkg
-- Purpose: Shared utility functions used across modules
-- Public: letter_grade, round_score, student_name (2 versions),
--         seats_left (2 versions), format_rwf
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

CREATE OR REPLACE PACKAGE reg_util_pkg AS
    -- Calculate letter grade from score (R6)
    FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2;
    
    -- Round score to nearest 0.5 (R5)
    FUNCTION round_score(p_score NUMBER) RETURN NUMBER;
    
    -- Get student name by ID
    FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2;
    
    -- Get student name from first and last name
    FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
    
    -- Calculate available seats by course ID
    FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER;
    
    -- Calculate available seats by course code
    FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER;
    
    -- Format amount as RWF currency
    FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2;
    
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- ===========================================
    -- FUNCTION: letter_grade
    -- Purpose: Convert numeric score to letter grade
    -- Parameters: p_score - numeric score (0-100)
    -- Returns: Letter grade A, B, C, D, F or NULL
    -- Rules: R6
    -- ===========================================
    FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= reg_constants_pkg.c_grade_A THEN
            RETURN 'A';
        ELSIF p_score >= reg_constants_pkg.c_grade_B THEN
            RETURN 'B';
        ELSIF p_score >= reg_constants_pkg.c_grade_C THEN
            RETURN 'C';
        ELSIF p_score >= reg_constants_pkg.c_grade_D THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END letter_grade;

    -- ===========================================
    -- FUNCTION: round_score
    -- Purpose: Round score to nearest 0.5
    -- Parameters: p_score - raw score
    -- Returns: Rounded score
    -- Rules: R5
    -- ===========================================
    FUNCTION round_score(p_score NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN ROUND(p_score * 2) / 2;
    END round_score;

    -- ===========================================
    -- FUNCTION: student_name (version 1)
    -- Purpose: Get student full name by ID
    -- Parameters: p_student_id - student ID
    -- Returns: First and last name or 'Unknown student'
    -- Rules: None
    -- ===========================================
    FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2 IS
        v_first_name VARCHAR2(50);
        v_last_name VARCHAR2(50);
    BEGIN
        SELECT first_name, last_name
        INTO v_first_name, v_last_name
        FROM STUDENTS
        WHERE student_id = p_student_id;
        
        RETURN student_name(v_first_name, v_last_name);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ===========================================
    -- FUNCTION: student_name (version 2)
    -- Purpose: Build full name from parts
    -- Parameters: p_first_name, p_last_name
    -- Returns: Formatted full name
    -- Rules: None
    -- ===========================================
    FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(INITCAP(p_first_name) || ' ' || INITCAP(p_last_name));
    END student_name;

    -- ===========================================
    -- FUNCTION: seats_left (version 1)
    -- Purpose: Calculate available seats by course ID
    -- Parameters: p_course_id - course ID
    -- Returns: Number of available seats or NULL
    -- Rules: R3
    -- ===========================================
    FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER IS
        v_max_students NUMBER;
        v_active_enrollments NUMBER;
    BEGIN
        -- Get max students for the course
        SELECT max_students
        INTO v_max_students
        FROM COURSES
        WHERE course_id = p_course_id;
        
        -- Count active enrollments
        SELECT COUNT(*)
        INTO v_active_enrollments
        FROM ENROLLMENTS
        WHERE course_id = p_course_id
        AND status = reg_constants_pkg.c_status_active;
        
        RETURN v_max_students - v_active_enrollments;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ===========================================
    -- FUNCTION: seats_left (version 2)
    -- Purpose: Calculate available seats by course code
    -- Parameters: p_course_code - course code
    -- Returns: Number of available seats or NULL
    -- Rules: R3
    -- ===========================================
    FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER IS
        v_course_id NUMBER;
    BEGIN
        -- Find course ID by code
        SELECT course_id
        INTO v_course_id
        FROM COURSES
        WHERE course_code = p_course_code;
        
        -- Call version 1 to avoid duplication
        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ===========================================
    -- FUNCTION: format_rwf
    -- Purpose: Format number as RWF currency
    -- Parameters: p_amount - numeric amount
    -- Returns: Formatted string like 'RWF 1,500,000'
    -- Rules: R10
    -- ===========================================
    FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
    END format_rwf;

END reg_util_pkg;
/

SHOW ERRORS;

PROMPT
PROMPT reg_util_pkg specification and body created successfully!
PROMPT
PROMPT Testing all functions in a SELECT statement:
PROMPT

-- Demonstrate that all functions work in SQL
SELECT 
    reg_util_pkg.letter_grade(85) AS letter_grade_test,
    reg_util_pkg.round_score(87.3) AS round_score_test,
    reg_util_pkg.student_name(1001) AS student_name_id,
    reg_util_pkg.student_name('john', 'DOE') AS student_name_parts,
    reg_util_pkg.seats_left(101) AS seats_left_id,
    reg_util_pkg.seats_left('CS101') AS seats_left_code,
    reg_util_pkg.format_rwf(1500000) AS format_rwf_test
FROM DUAL;

PROMPT
PROMPT Overloading explanation:
PROMPT Oracle distinguishes overloaded functions by their parameter signatures.
PROMPT student_name(NUMBER) vs student_name(VARCHAR2, VARCHAR2) have different types.
PROMPT seats_left(NUMBER) vs seats_left(VARCHAR2) have different types.
PROMPT Two versions with the same parameter types (e.g., both taking a single NUMBER)
PROMPT would not work because Oracle could not determine which version to call.
