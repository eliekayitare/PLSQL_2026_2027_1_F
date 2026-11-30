-- ============================================================================
-- SCRIPT  : 02_trg_support_pkg.sql
-- PURPOSE : Phase 1 - Trigger Support Package (Central Error Codes,
--           Standardized Error Raising, and Maintenance Mode Flag)
-- MODULE  : Registrar Module 2.0 - Triggers
-- ============================================================================
-- ============================================================================
-- PACKAGE : trg_support_pkg
-- Purpose : Centralizes custom error codes (-20101 to -20109), formats and
--           raises standardized application errors for triggers, and manages
--           the session-level maintenance mode flag (Rule R10).
-- Public  : c_err_* constants (9), raise_error, set_maintenance_mode,
--           is_maintenance_mode
-- Rules   : R1, R3, R4, R5, R6, R9, R10, R11
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- Error-code constants (Rules R1, R3, R4, R5, R6, R9, R10, R11)
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Raises a standardized RAISE_APPLICATION_ERROR using p_code and optional detail
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Toggles maintenance mode ON (TRUE) or OFF (FALSE) for Rule R10
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

    -- Returns TRUE when maintenance mode is active, FALSE otherwise
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- Private session state flag for Rule R10 (initialised to FALSE)
    g_maintenance_mode BOOLEAN := FALSE;

    -- ========================================================================
    -- PRIVATE FUNCTION: get_error_text
    -- Purpose : Maps each custom error code constant to its standard message
    -- Params  : p_code IN PLS_INTEGER
    -- Returns : Standard message prefix string
    -- ========================================================================
    FUNCTION get_error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student    THEN RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN RETURN 'Student is not Active';
            WHEN c_err_course_full        THEN RETURN 'Course is full';
            WHEN c_err_invalid_score      THEN RETURN 'Invalid score';
            WHEN c_err_grade_change       THEN RETURN 'Direct grade modification is not allowed';
            WHEN c_err_course_in_use      THEN RETURN 'Course still has enrollments';
            WHEN c_err_capacity_too_low   THEN RETURN 'New capacity is below Active enrollments';
            WHEN c_err_maintenance_mode   THEN RETURN 'Maintenance mode is active';
            WHEN c_err_gpa_too_low        THEN RETURN 'GPA too low for 500-level course';
            ELSE RETURN 'Registrar rule violation';
        END CASE;
    END get_error_text;

    -- ========================================================================
    -- PUBLIC PROCEDURE: raise_error
    -- Purpose : Builds standardized message from get_error_text + p_detail
    --           and invokes RAISE_APPLICATION_ERROR.
    -- Params  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
    -- ========================================================================
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_msg VARCHAR2(2000);
    BEGIN
        v_msg := get_error_text(p_code);

        IF p_detail IS NOT NULL AND TRIM(p_detail) IS NOT NULL THEN
            v_msg := v_msg || ': ' || TRIM(p_detail);
        END IF;

        RAISE_APPLICATION_ERROR(p_code, SUBSTR(v_msg, 1, 2000));
    END raise_error;

    -- ========================================================================
    -- PUBLIC PROCEDURE: set_maintenance_mode
    -- Purpose : Sets private g_maintenance_mode flag (Rule R10)
    -- Params  : p_on IN BOOLEAN
    -- ========================================================================
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- ========================================================================
    -- PUBLIC FUNCTION: is_maintenance_mode
    -- Purpose : Returns current state of private g_maintenance_mode flag
    -- Returns : BOOLEAN
    -- ========================================================================
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- ----------------------------------------------------------------------------
-- PHASE 1 VERIFICATION BLOCK
-- Tests raise_error with two constants and confirms Assignment 5 reg_util_pkg
-- ----------------------------------------------------------------------------
SET SERVEROUTPUT ON;
DECLARE
    v_rounded NUMBER;
    v_grade   VARCHAR2(2);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Testing trg_support_pkg.raise_error ---');

    -- Test 1: c_err_course_full (-20103)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'CS202 has 25 of 25 seats taken'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE = ' || SQLCODE ||
                                 ' (Matches -20103? ' ||
                                 CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'YES' ELSE 'NO' END || ')');
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLERRM = ' || SQLERRM);
    END;

    -- Test 2: c_err_gpa_too_low (-20109)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student 1016 GPA is below 3.00 for CS501'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE = ' || SQLCODE ||
                                 ' (Matches -20109? ' ||
                                 CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN 'YES' ELSE 'NO' END || ')');
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLERRM = ' || SQLERRM);
    END;

    -- Test 3: Verify Assignment 5 reg_util_pkg helpers still work properly
    v_rounded := reg_util_pkg.round_score(87.3);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg check -> round_score(87.3) = ' || v_rounded ||
                         ', letter_grade(' || v_rounded || ') = ' || v_grade);
END;
/