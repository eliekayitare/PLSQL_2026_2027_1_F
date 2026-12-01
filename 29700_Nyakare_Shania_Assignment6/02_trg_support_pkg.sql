-- ============================================================================
-- SCRIPT: 02_trg_support_pkg.sql
-- PHASE : Phase 1 - trg_support_pkg (error codes and maintenance mode)
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, standard error messages and maintenance mode for the triggers
-- Public  : c_err_invalid_student, c_err_student_not_active,
--           c_err_course_full, c_err_invalid_score,
--           c_err_grade_change, c_err_course_in_use,
--           c_err_capacity_too_low, c_err_maintenance_mode,
--           c_err_gpa_too_low, raise_error,
--           set_maintenance_mode, is_maintenance_mode
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- Every trigger raises its errors through raise_error, so all the messages have the same format.
CREATE OR REPLACE PACKAGE trg_support_pkg AS
    -- Error codes of the rules table (R1 to R11)
    c_err_invalid_student     CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active  CONSTANT PLS_INTEGER := -20102;
    c_err_course_full         CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score       CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change        CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use       CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low    CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode    CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low         CONSTANT PLS_INTEGER := -20109;

    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Maintenance flag (R10). Private, so it can only change through set_maintenance_mode.
    g_maintenance BOOLEAN := FALSE;

    -- ------------------------------------------------------------------------
    -- error_text (private)
    -- Purpose : standard text of each error code
    -- Params  : p_code - one of the c_err_ constants
    -- ------------------------------------------------------------------------
    FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not Active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed on its own'
                   WHEN c_err_course_in_use      THEN 'Course is in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity is too low'
                   WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
                   WHEN c_err_gpa_too_low        THEN 'GPA is too low for this course'
                   ELSE 'Unknown error'
               END;
    END error_text;

    -- ------------------------------------------------------------------------
    -- raise_error
    -- Purpose : raises the error with the standard message, for example
    --           'ORA-20103: Course is full: CS202 has 25 of 25 seats taken'
    -- Params  : p_code - error code constant, p_detail - optional detail text
    -- ------------------------------------------------------------------------
    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        RAISE_APPLICATION_ERROR(p_code,
            'ORA' || TO_CHAR(p_code) || ': ' || error_text(p_code)
            || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
    END raise_error;

    -- ------------------------------------------------------------------------
    -- set_maintenance_mode
    -- Purpose : switches the maintenance mode on or off
    -- Params  : p_on - TRUE for on, FALSE for off
    -- ------------------------------------------------------------------------
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- ------------------------------------------------------------------------
    -- is_maintenance_mode
    -- Purpose : tells if the maintenance mode is on
    -- ------------------------------------------------------------------------
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- ============================================================================
-- Package test (before any trigger is written)
-- Two different codes, each in its own inner block with a WHEN OTHERS handler.
-- ============================================================================
BEGIN
    -- Test 1: course full
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
        DBMS_OUTPUT.PUT_LINE('Test 1: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1: SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Test 1: SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('Test 1: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 1: FAIL');
            END IF;
    END;

    -- Test 2: invalid score, no detail
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
        DBMS_OUTPUT.PUT_LINE('Test 2: FAIL - no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2: SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Test 2: SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('Test 2: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 2: FAIL');
            END IF;
    END;

    -- Test 3: maintenance mode starts FALSE, changes only through the procedure
    DBMS_OUTPUT.PUT_LINE('Maintenance at start : '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('Maintenance after ON  : '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('Maintenance after OFF : '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/

-- The Assignment 5 functions still return the right values
SELECT
    reg_util_pkg.letter_grade(95)    AS grade_95,
    reg_util_pkg.letter_grade(85)    AS grade_85,
    reg_util_pkg.letter_grade(72)    AS grade_72,
    reg_util_pkg.letter_grade(61)    AS grade_61,
    reg_util_pkg.letter_grade(40)    AS grade_40,
    reg_util_pkg.round_score(87.3)   AS round_87_3,
    reg_util_pkg.round_score(87.2)   AS round_87_2
FROM dual;