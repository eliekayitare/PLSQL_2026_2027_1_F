-- ============================================================================
-- Script : 02_trg_support_pkg.sql
-- Purpose: Phase 1 - Package trg_support_pkg for centralized trigger error
--          codes, formatted error raising, and maintenance mode state, plus
--          verification tests for trg_support_pkg and reg_util_pkg.
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================

SET SERVEROUTPUT ON;

-- 1. Package Specification
CREATE OR REPLACE PACKAGE trg_support_pkg AS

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

    -- Raise a standardized application error using the constants above
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Toggle and inspect maintenance mode for Rule R10
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

-- 2. Package Body
CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private package state variable (only modifiable via set_maintenance_mode)
    g_maintenance_mode BOOLEAN := FALSE;

    -- Private helper returning the standard base message for each error code
    FUNCTION get_error_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN
                RETURN 'Student is not Active';
            WHEN c_err_course_full THEN
                RETURN 'Course is full';
            WHEN c_err_invalid_score THEN
                RETURN 'Invalid score';
            WHEN c_err_grade_change THEN
                RETURN 'Direct grade modification is not allowed';
            WHEN c_err_course_in_use THEN
                RETURN 'Course cannot be deleted while enrollments exist';
            WHEN c_err_capacity_too_low THEN
                RETURN 'Course capacity cannot be lower than active enrollments';
            WHEN c_err_maintenance_mode THEN
                RETURN 'System is in maintenance mode; enrollment changes are blocked';
            WHEN c_err_gpa_too_low THEN
                RETURN 'Student GPA is too low for a 500-level course';
            ELSE
                RETURN 'Registrar business rule violation';
        END CASE;
    END get_error_message;

    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_msg VARCHAR2(500);
    BEGIN
        v_msg := get_error_message(p_code);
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

-- 3. Phase 1 Verification Test Block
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
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE: ' || SQLCODE || ' (Expected: ' || trg_support_pkg.c_err_course_full || ')');
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLERRM: ' || SQLERRM);
    END;

    -- Test 2: c_err_gpa_too_low (-20109)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student 1016 has GPA 2.45, minimum 3.00 required for CS501'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE: ' || SQLCODE || ' (Expected: ' || trg_support_pkg.c_err_gpa_too_low || ')');
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLERRM: ' || SQLERRM);
    END;

    -- Test 3: Maintenance mode toggle
    DBMS_OUTPUT.PUT_LINE('--- Testing Maintenance Mode ---');
    trg_support_pkg.set_maintenance_mode(TRUE);
    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance mode ON: TRUE');
    END IF;
    trg_support_pkg.set_maintenance_mode(FALSE);
    IF NOT trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance mode OFF: FALSE');
    END IF;

    -- Test 4: Verify Assignment 5 reg_util_pkg functions
    DBMS_OUTPUT.PUT_LINE('--- Testing reg_util_pkg (Assignment 5) ---');
    v_rounded := reg_util_pkg.round_score(87.3);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    DBMS_OUTPUT.PUT_LINE('round_score(87.3) = ' || v_rounded || ' -> letter_grade = ' || v_grade);

    v_rounded := reg_util_pkg.round_score(92.74);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    DBMS_OUTPUT.PUT_LINE('round_score(92.74) = ' || v_rounded || ' -> letter_grade = ' || v_grade);
END;
/