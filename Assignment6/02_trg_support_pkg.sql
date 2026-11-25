-- ============================================================================
-- PACKAGE: trg_support_pkg
-- Purpose: Centralized trigger error constants (-20101..-20109), standardized
--          error raising, and session maintenance mode flag (R1-R11).
-- Public : c_err_invalid_student .. c_err_gpa_too_low, raise_error,
--          set_maintenance_mode, is_maintenance_mode
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

CREATE OR REPLACE PACKAGE trg_support_pkg IS
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS
    g_maintenance_mode BOOLEAN := FALSE;

    FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
            WHEN c_err_invalid_student    THEN 'Invalid student data or status'
            WHEN c_err_student_not_active THEN 'Student is not Active'
            WHEN c_err_course_full        THEN 'Course is full'
            WHEN c_err_invalid_score      THEN 'Score must be between 0 and 100'
            WHEN c_err_grade_change       THEN 'Grade cannot be changed without changing score'
            WHEN c_err_course_in_use      THEN 'Course cannot be deleted while enrollments exist'
            WHEN c_err_capacity_too_low   THEN 'max_students cannot be less than Active enrollments'
            WHEN c_err_maintenance_mode   THEN 'Enrollments are locked during maintenance mode'
            WHEN c_err_gpa_too_low        THEN 'GPA is below 3.0 required for 500-level course'
            ELSE 'Registrar rule violation'
        END;
    END error_text;

    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL) IS
        v_msg VARCHAR2(500) := error_text(p_code);
    BEGIN
        IF p_detail IS NOT NULL THEN
            v_msg := v_msg || ': ' || p_detail;
        END IF;
        RAISE_APPLICATION_ERROR(p_code, SUBSTR(v_msg, 1, 500));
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

-- Phase 1 test block
SET SERVEROUTPUT ON;
BEGIN
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE=' || SQLCODE || ' | SQLERRM=' || SQLERRM);
    END;

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'CS501 requires 3.00');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE=' || SQLCODE || ' | SQLERRM=' || SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('round_score(87.3)=' || reg_util_pkg.round_score(87.3)
                         || ', letter_grade(87.5)=' || reg_util_pkg.letter_grade(87.5));
END;
/