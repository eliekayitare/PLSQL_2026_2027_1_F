-- =============================================================================
-- PACKAGE : trg_support_pkg
-- Purpose : Standardized trigger error codes, error raising, and maintenance mode (R1-R11)
-- Public  : c_err_invalid_student, c_err_student_not_active, c_err_course_full,
--           c_err_invalid_score, c_err_grade_change, c_err_course_in_use,
--           c_err_capacity_too_low, c_err_maintenance_mode, c_err_gpa_too_low,
--           raise_error, set_maintenance_mode, is_maintenance_mode
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- Application error-code constants (-20101 to -20109)
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Raises formatted application error using standard message prefix
    PROCEDURE raise_error (
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Controls maintenance mode flag for rule R10
    PROCEDURE set_maintenance_mode (
        p_on IN BOOLEAN
    );

    -- Returns current maintenance mode flag state
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- Private maintenance mode flag initialized to FALSE
    g_maintenance_mode BOOLEAN := FALSE;

    -- Purpose : Private helper mapping error code constants to standard messages
    -- Params  : p_code IN PLS_INTEGER
    -- Rules   : R1, R3, R4, R5, R6, R9, R10, R11
    FUNCTION get_error_text (
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student    THEN RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN RETURN 'Student is not active';
            WHEN c_err_course_full        THEN RETURN 'Course is full';
            WHEN c_err_invalid_score      THEN RETURN 'Invalid score value';
            WHEN c_err_grade_change       THEN RETURN 'Grade cannot be changed directly without changing score';
            WHEN c_err_course_in_use      THEN RETURN 'Course has existing enrollments and cannot be deleted';
            WHEN c_err_capacity_too_low   THEN RETURN 'New max_students is below current Active enrollments';
            WHEN c_err_maintenance_mode   THEN RETURN 'Enrollments table is currently in maintenance mode';
            WHEN c_err_gpa_too_low        THEN RETURN 'Student GPA does not meet minimum requirement for 500-level course';
            ELSE RETURN 'Registrar rule violation';
        END CASE;
    END get_error_text;

    -- Purpose : Builds message and calls RAISE_APPLICATION_ERROR
    -- Params  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
    -- Rules   : R1, R3, R4, R5, R6, R9, R10, R11
    PROCEDURE raise_error (
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_full_msg VARCHAR2(2048);
    BEGIN
        v_full_msg := get_error_text(p_code);
        IF p_detail IS NOT NULL THEN
            v_full_msg := v_full_msg || ': ' || p_detail;
        END IF;
        RAISE_APPLICATION_ERROR(p_code, v_full_msg);
    END raise_error;

    -- Purpose : Sets private maintenance mode flag (R10)
    -- Params  : p_on IN BOOLEAN
    -- Rules   : R10
    PROCEDURE set_maintenance_mode (
        p_on IN BOOLEAN
    ) IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- Purpose : Returns current maintenance mode flag state (R10)
    -- Params  : None
    -- Rules   : R10
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- Phase 1 Verification Block: Test raise_error with two codes + Assignment 5 reg_util_pkg
SET SERVEROUTPUT ON;
DECLARE
    v_grade   VARCHAR2(2);
    v_rounded NUMBER;
BEGIN
    -- Test 1: c_err_course_full (-20103)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'CS202 has 25 of 25 seats taken'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 -> SQLCODE: ' || SQLCODE ||
                                 ' (Matches -20103: ' || CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'YES' ELSE 'NO' END || ')');
            DBMS_OUTPUT.PUT_LINE('          SQLERRM: ' || SQLERRM);
    END;

    -- Test 2: c_err_gpa_too_low (-20109)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'GPA 2.45 is below required 3.00'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 -> SQLCODE: ' || SQLCODE ||
                                 ' (Matches -20109: ' || CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN 'YES' ELSE 'NO' END || ')');
            DBMS_OUTPUT.PUT_LINE('          SQLERRM: ' || SQLERRM);
    END;

    -- Verify Assignment 5 reg_util_pkg functions still work properly
    v_rounded := reg_util_pkg.round_score(87.3);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg check -> 87.3 rounded = ' || v_rounded || ', letter_grade = ' || v_grade);
END;
/