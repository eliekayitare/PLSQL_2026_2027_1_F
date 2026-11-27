-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 02_trg_support_pkg.sql
-- Phase   : 1 - trg_support_pkg: error codes and maintenance mode
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: error codes, one
--           standard way to raise errors, and the maintenance
--           mode flag (R10)
-- Public  : c_err_invalid_student, c_err_student_not_active,
--           c_err_course_full, c_err_invalid_score,
--           c_err_grade_change, c_err_course_in_use,
--           c_err_capacity_too_low, c_err_maintenance_mode,
--           c_err_gpa_too_low, c_status_inactive,
--           c_status_suspended, c_status_graduated,
--           c_enrollment_dropped, raise_error,
--           set_maintenance_mode, is_maintenance_mode
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PACKAGE trg_support_pkg
IS
    -- Error codes (rules table of the assignment)
    c_err_invalid_student     CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active  CONSTANT PLS_INTEGER := -20102;
    c_err_course_full         CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score       CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change        CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use       CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low    CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode    CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low         CONSTANT PLS_INTEGER := -20109;

    -- Status values used by the triggers. 'Active' for students and for
    -- enrollments already exists in reg_constants_pkg (Assignment 5).
    c_status_inactive    CONSTANT VARCHAR2(20) := 'Inactive';
    c_status_suspended   CONSTANT VARCHAR2(20) := 'Suspended';
    c_status_graduated   CONSTANT VARCHAR2(20) := 'Graduated';
    c_enrollment_dropped CONSTANT VARCHAR2(20) := 'Dropped';

    -- Raises the error p_code with the standard text for that code,
    -- followed by the detail
    PROCEDURE raise_error (
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Rule R10: switch the maintenance mode on or off
    PROCEDURE set_maintenance_mode (
        p_on IN BOOLEAN
    );

    FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY trg_support_pkg
IS
    -- PRIVATE: the maintenance flag. It can only be changed through
    -- set_maintenance_mode, so no other program can set it directly.
    g_maintenance BOOLEAN := FALSE;

    ----------------------------------------------------------------
    -- message_for (PRIVATE)
    -- Purpose : the standard text of each error code. Private because
    --           only raise_error needs it; callers never build messages.
    -- Params  : p_code IN PLS_INTEGER
    -- Returns : VARCHAR2
    ----------------------------------------------------------------
    FUNCTION message_for (
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'A grade cannot be changed on its own'
                   WHEN c_err_course_in_use      THEN 'Course is still in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity is lower than the active enrollments'
                   WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
                   WHEN c_err_gpa_too_low        THEN 'GPA is too low for a 500-level course'
                   ELSE 'Unknown error'
               END;
    END message_for;

    ----------------------------------------------------------------
    -- raise_error
    -- Purpose : raises the application error p_code with the message
    --           '<standard text>: <detail>'. The error then reads, for
    --           example: ORA-20103: Course is full: CS202 has 25 of 25
    --           seats taken. No COMMIT or ROLLBACK here.
    -- Params  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
    ----------------------------------------------------------------
    PROCEDURE raise_error (
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
    BEGIN
        RAISE_APPLICATION_ERROR(p_code,
            SUBSTR(message_for(p_code)
                   || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END,
                   1, 2000));
    END raise_error;

    ----------------------------------------------------------------
    -- set_maintenance_mode
    -- Purpose : switches the maintenance mode on (TRUE) or off (FALSE)
    -- Params  : p_on IN BOOLEAN (NULL is treated as FALSE)
    -- Rules   : R10
    ----------------------------------------------------------------
    PROCEDURE set_maintenance_mode (
        p_on IN BOOLEAN
    )
    IS
    BEGIN
        g_maintenance := NVL(p_on, FALSE);
    END set_maintenance_mode;

    ----------------------------------------------------------------
    -- is_maintenance_mode
    -- Purpose : tells whether the maintenance mode is on
    -- Returns : BOOLEAN
    -- Rules   : R10
    ----------------------------------------------------------------
    FUNCTION is_maintenance_mode RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance;
    END is_maintenance_mode;
END trg_support_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Test of the package, before any trigger exists
-- ------------------------------------------------------------
DECLARE
    v_text VARCHAR2(5);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- raise_error with two different codes');

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE equals c_err_course_full');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: SQLCODE is not c_err_course_full');
            END IF;
    END;

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'Score 105 is outside 0 to 100');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE equals c_err_invalid_score');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: SQLCODE is not c_err_invalid_score');
            END IF;
    END;

    DBMS_OUTPUT.PUT_LINE('--- maintenance mode (starts FALSE, only the procedure changes it)');
    v_text := CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END;
    DBMS_OUTPUT.PUT_LINE('At the start      : ' || v_text);
    trg_support_pkg.set_maintenance_mode(TRUE);
    v_text := CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END;
    DBMS_OUTPUT.PUT_LINE('After set (TRUE)  : ' || v_text);
    trg_support_pkg.set_maintenance_mode(FALSE);
    v_text := CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END;
    DBMS_OUTPUT.PUT_LINE('After set (FALSE) : ' || v_text);

    DBMS_OUTPUT.PUT_LINE('--- Assignment 5 functions still return the right values');
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg.letter_grade(92.5) = ' || reg_util_pkg.letter_grade(92.5));
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg.letter_grade(78.5) = ' || reg_util_pkg.letter_grade(78.5));
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg.round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('reg_util_pkg.round_score(91.2)  = ' || reg_util_pkg.round_score(91.2));
END;
/
