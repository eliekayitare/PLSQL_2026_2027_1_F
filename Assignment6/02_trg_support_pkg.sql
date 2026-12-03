-- ============================================================
-- PACKAGE: trg_support_pkg
-- Purpose: Centralized custom error handling (ORA-20101 to
--          ORA-20109) and session maintenance mode flag for
--          Registrar Module triggers (Rules R1 - R11)
-- Public : Error constants (c_err_invalid_student .. c_err_gpa_too_low),
--          raise_error,
--          set_maintenance_mode,
--          is_maintenance_mode
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS

    -- Custom application error code constants (Rules R1 - R11)
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Formats standard message and raises application error
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Toggles maintenance mode on or off (Rule R10)
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    );

    -- Returns TRUE when maintenance mode is active, FALSE otherwise
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private maintenance mode flag initialized to FALSE
    g_maintenance_mode BOOLEAN := FALSE;

    -- ============================================================
    -- PRIVATE FUNCTION: get_error_text
    -- Purpose: Maps custom error codes to standard base messages
    -- ============================================================
    FUNCTION get_error_text(
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student    THEN RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN RETURN 'Student is not active';
            WHEN c_err_course_full        THEN RETURN 'Course is full';
            WHEN c_err_invalid_score      THEN RETURN 'Invalid score';
            WHEN c_err_grade_change       THEN RETURN 'Direct grade change is not allowed';
            WHEN c_err_course_in_use      THEN RETURN 'Course cannot be deleted while in use';
            WHEN c_err_capacity_too_low   THEN RETURN 'Capacity cannot be lower than active enrollments';
            WHEN c_err_maintenance_mode   THEN RETURN 'Enrollments table is in maintenance mode';
            WHEN c_err_gpa_too_low        THEN RETURN 'GPA is too low for 500-level course';
            ELSE RETURN 'Registrar rule violation';
        END CASE;
    END get_error_text;

    -- ============================================================
    -- PUBLIC PROCEDURE: raise_error
    -- Purpose: Builds standardized error string and invokes
    --          RAISE_APPLICATION_ERROR
    -- ============================================================
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_full_msg VARCHAR2(500);
    BEGIN
        v_full_msg := get_error_text(p_code);

        IF p_detail IS NOT NULL THEN
            v_full_msg := v_full_msg || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_full_msg);
    END raise_error;

    -- ============================================================
    -- PUBLIC PROCEDURE: set_maintenance_mode
    -- Purpose: Updates private maintenance flag (Rule R10)
    -- ============================================================
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    ) IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- ============================================================
    -- PUBLIC FUNCTION: is_maintenance_mode
    -- Purpose: Exposes read-only status of maintenance flag
    -- ============================================================
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- ------------------------------------------------------------
-- Phase 1 Verification Block
-- Tests raise_error with two error codes and verifies
-- reg_util_pkg.letter_grade and round_score from Assignment 5.
-- ------------------------------------------------------------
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
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE: ' || SQLCODE || ' (Matches constant: ' ||
                                 CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'YES' ELSE 'NO' END || ')');
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLERRM: ' || SQLERRM);
    END;

    -- Test 2: c_err_gpa_too_low (-20109)
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'CS501 requires GPA >= 3.00'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE: ' || SQLCODE || ' (Matches constant: ' ||
                                 CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN 'YES' ELSE 'NO' END || ')');
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLERRM: ' || SQLERRM);
    END;

    -- Test 3: Verify Assignment 5 reg_util_pkg functions
    v_rounded := reg_util_pkg.round_score(87.3);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg check -> round_score(87.3) = ' || v_rounded || ', letter_grade = ' || v_grade);
END;
/