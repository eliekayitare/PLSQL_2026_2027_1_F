-- ==============================================================================
--  FILE    : 02_trg_support_pkg.sql
--  PHASE   : Phase 1 - trg_support_pkg (Error Codes & Maintenance Mode)
--  COURSE  : INSY 8311 - Database Development with PL/SQL
--  AUTHOR  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE trg_support_pkg IS
    -- Standardized error-code constants (Rules R1 - R11)
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Raises formatted application error
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Controls and queries maintenance mode (Rule R10)
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS
    -- Private session state flag initialized to FALSE
    g_maintenance_mode BOOLEAN := FALSE;

    -- Private helper returning standard text for each error code
    FUNCTION get_error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student    THEN RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN RETURN 'Student is not active';
            WHEN c_err_course_full        THEN RETURN 'Course is full';
            WHEN c_err_invalid_score      THEN RETURN 'Invalid score';
            WHEN c_err_grade_change       THEN RETURN 'Direct grade modification not allowed';
            WHEN c_err_course_in_use      THEN RETURN 'Course is in use';
            WHEN c_err_capacity_too_low   THEN RETURN 'Course capacity too low';
            WHEN c_err_maintenance_mode   THEN RETURN 'System is in maintenance mode';
            WHEN c_err_gpa_too_low        THEN RETURN 'GPA too low for 500-level course';
            ELSE RETURN 'Registrar business rule violation';
        END CASE;
    END get_error_text;

    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_message VARCHAR2(2048);
    BEGIN
        v_message := get_error_text(p_code);
        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;
        RAISE_APPLICATION_ERROR(p_code, v_message);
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

-- -----------------------------------------------------------------------------
-- Phase 1 Verification Block
-- -----------------------------------------------------------------------------
DECLARE
    v_rounded NUMBER;
    v_grade   VARCHAR2(5);
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== PHASE 1: TESTING trg_support_pkg & reg_util_pkg ===');

    -- Test 1: raise_error with c_err_course_full (-20103)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'CS202 has 25 of 25 seats taken'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE: ' || SQLCODE || ' | SQLERRM: ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('Test 1 Result : PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 1 Result : FAIL');
            END IF;
    END;

    -- Test 2: raise_error with c_err_gpa_too_low (-20109)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'CS501 requires GPA >= 3.0'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE: ' || SQLCODE || ' | SQLERRM: ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('Test 2 Result : PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 2 Result : FAIL');
            END IF;
    END;

    -- Test 3: Maintenance mode toggle
    trg_support_pkg.set_maintenance_mode(TRUE);
    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance Mode ON : PASS');
    END IF;
    trg_support_pkg.set_maintenance_mode(FALSE);
    IF NOT trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance Mode OFF: PASS');
    END IF;

    -- Test 4: Verify Assignment 5 reg_util_pkg functions
    v_rounded := reg_util_pkg.round_score(87.3);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg check -> round_score(87.3) = ' || v_rounded ||
                         ', letter_grade = ' || v_grade);
END;
/