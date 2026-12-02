-- ===========================================
-- PACKAGE: trg_support_pkg
-- Purpose: Error codes, messages and maintenance mode for triggers
-- Public: Error constants, raise_error, maintenance mode functions
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS
    -- Error code constants
    c_err_invalid_student CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low CONSTANT PLS_INTEGER := -20109;
    
    -- Raise application error with standard message
    PROCEDURE raise_error(
        p_code IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );
    
    -- Maintenance mode management
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION is_maintenance_mode RETURN BOOLEAN;
    
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private variable for maintenance mode
    v_maintenance_mode BOOLEAN := FALSE;
    
    -- Private function to get error message
    FUNCTION get_error_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN
                RETURN 'Student is not active';
            WHEN c_err_course_full THEN
                RETURN 'Course is full';
            WHEN c_err_invalid_score THEN
                RETURN 'Invalid score';
            WHEN c_err_grade_change THEN
                RETURN 'Grade cannot be changed directly';
            WHEN c_err_course_in_use THEN
                RETURN 'Course has enrollments and cannot be deleted';
            WHEN c_err_capacity_too_low THEN
                RETURN 'New capacity is below current active enrollments';
            WHEN c_err_maintenance_mode THEN
                RETURN 'System is in maintenance mode';
            WHEN c_err_gpa_too_low THEN
                RETURN 'GPA too low for 500-level course';
            ELSE
                RETURN 'Unknown error';
        END CASE;
    END get_error_message;
    
    -- Public procedure to raise error
    PROCEDURE raise_error(
        p_code IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_message VARCHAR2(500);
    BEGIN
        v_message := 'ORA' || p_code || ': ' || get_error_message(p_code);
        
        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;
        
        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;
    
    -- Set maintenance mode
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        v_maintenance_mode := p_on;
        IF p_on THEN
            DBMS_OUTPUT.PUT_LINE('Maintenance mode: ON');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Maintenance mode: OFF');
        END IF;
    END set_maintenance_mode;
    
    -- Check maintenance mode
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN v_maintenance_mode;
    END is_maintenance_mode;
    
END trg_support_pkg;
/

SHOW ERRORS;

PROMPT
PROMPT trg_support_pkg created successfully.
PROMPT
PROMPT Testing the package...
PROMPT

-- Test error raising
DECLARE
    v_sqlcode NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Test 1: Testing error code -20102');
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student 1001'
        );
    EXCEPTION
        WHEN OTHERS THEN
            v_sqlcode := SQLCODE;
            DBMS_OUTPUT.PUT_LINE('Caught error: ' || SQLERRM);
            IF v_sqlcode = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: Error code matches');
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Error code does not match');
            END IF;
    END;
    
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Test 2: Testing error code -20103');
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'CS202 has 25 of 25 seats'
        );
    EXCEPTION
        WHEN OTHERS THEN
            v_sqlcode := SQLCODE;
            DBMS_OUTPUT.PUT_LINE('Caught error: ' || SQLERRM);
            IF v_sqlcode = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('✓ PASS: Error code matches');
            ELSE
                DBMS_OUTPUT.PUT_LINE('✗ FAIL: Error code does not match');
            END IF;
    END;
END;
/

PROMPT
PROMPT Testing Assignment 5 functions...

SELECT 
    reg_util_pkg.letter_grade(85) AS grade_test,
    reg_util_pkg.round_score(87.3) AS round_test
FROM DUAL;

PROMPT
PROMPT Package tests completed.
