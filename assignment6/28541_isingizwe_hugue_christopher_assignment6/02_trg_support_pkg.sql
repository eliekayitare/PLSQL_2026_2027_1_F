-- ============================================================
-- File   : 02_trg_support_pkg.sql
-- Phase  : 1 - trg_support_pkg (error codes and maintenance mode)
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Rules  : R10 (maintenance mode) + shared error handling R1-R11
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 200

-- ------------------------------------------------------------
-- Specification
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE trg_support_pkg AS

    -- Error-code constants (one per error in the rules table)
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Raises the application error with a standard message + detail
    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL);

    -- Maintenance mode (rule R10)
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
    FUNCTION  is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Body
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private flag: can only be changed through set_maintenance_mode
    g_maintenance BOOLEAN := FALSE;

    -- Private function: standard text for each error code
    FUNCTION get_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed directly; change the score instead'
                   WHEN c_err_course_in_use      THEN 'Course still has enrollments and cannot be deleted'
                   WHEN c_err_capacity_too_low   THEN 'Capacity is lower than the current Active enrollments'
                   WHEN c_err_maintenance_mode   THEN 'Enrollments are locked: maintenance mode is ON'
                   WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
                   ELSE 'Unknown error'
               END;
    END get_message;

    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        -- Oracle itself prefixes the text with 'ORA-20103: '
        RAISE_APPLICATION_ERROR(
            p_code,
            get_message(p_code) ||
            CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
    END raise_error;

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance := NVL(p_on, FALSE);
    END set_maintenance_mode;

    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance;
    END is_maintenance_mode;

END trg_support_pkg;
/
SHOW ERRORS

-- Check status
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG';

-- ------------------------------------------------------------
-- Test 1: raise_error with two different codes
-- ------------------------------------------------------------
BEGIN
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM  = ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                                      THEN 'PASS' ELSE 'FAIL' END);
    END;

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'GPA 2.5 is below 3.0');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM  = ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low
                                      THEN 'PASS' ELSE 'FAIL' END);
    END;
END;
/

-- ------------------------------------------------------------
-- Test 2: maintenance mode (default FALSE, on, off)
-- ------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('Default : ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After ON: ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After OFF: ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/

-- ------------------------------------------------------------
-- Test 3: Assignment 5 helpers still work
-- ------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('letter_grade(95)   = ' || reg_util_pkg.letter_grade(95));
    DBMS_OUTPUT.PUT_LINE('letter_grade(89.5) = ' || reg_util_pkg.letter_grade(89.5));
    DBMS_OUTPUT.PUT_LINE('letter_grade(72)   = ' || reg_util_pkg.letter_grade(72));
    DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5));
    DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('round_score(87.8)  = ' || reg_util_pkg.round_score(87.8));
    DBMS_OUTPUT.PUT_LINE('round_score(72.2)  = ' || reg_util_pkg.round_score(72.2));
END;
/

