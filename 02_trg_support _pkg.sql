-- ============================================================================
-- File: 02_trg_support_pkg.sql
-- Phase 1: Support Package (Error Codes & Maintenance Mode)
--Names: Manirarora Remy 
-- ID:28949
-- ============================================================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS
    -- Error-code constants
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Error raising procedure
    PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);

    -- Maintenance mode controls
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
    -- Private package state variable for R10
    g_maintenance_mode BOOLEAN := FALSE;

    -- Private helper to map error codes to standard messages
    FUNCTION get_error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student    THEN RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN RETURN 'Student is not active';
            WHEN c_err_course_full        THEN RETURN 'Course is full';
            WHEN c_err_invalid_score      THEN RETURN 'Invalid score';
            WHEN c_err_grade_change       THEN RETURN 'Direct grade modification not allowed';
            WHEN c_err_course_in_use      THEN RETURN 'Course cannot be deleted while in use';
            WHEN c_err_capacity_too_low   THEN RETURN 'Capacity cannot be lower than active enrollments';
            WHEN c_err_maintenance_mode   THEN RETURN 'System is in maintenance mode';
            WHEN c_err_gpa_too_low        THEN RETURN 'Student GPA does not meet course requirement';
            ELSE RETURN 'Application rule violation';
        END CASE;
    END get_error_text;

    PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
        v_msg VARCHAR2(2000);
    BEGIN
        v_msg := get_error_text(p_code);
        IF p_detail IS NOT NULL THEN
            v_msg := v_msg || ': ' || p_detail;
        END IF;
        RAISE_APPLICATION_ERROR(p_code, v_msg);
    END raise_error;

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;
END trg_support_pkg;
/


SET SERVEROUTPUT ON;
BEGIN
    -- Test 1: Raise c_err_course_full
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE: ' || SQLCODE || ' | Msg: ' || SQLERRM);
    END;

    -- Test 2: Raise c_err_gpa_too_low
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'GPA 2.5 < 3.0');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE: ' || SQLCODE || ' | Msg: ' || SQLERRM);
    END;

    -- Test 3: Verify Assignment 5 reg_util_pkg functions
    DBMS_OUTPUT.PUT_LINE('Round 87.3 -> ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('Grade 87.5 -> ' || reg_util_pkg.letter_grade(87.5));
END;
/

