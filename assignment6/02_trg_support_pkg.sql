-- 02_trg_support_pkg.sql | Phase 1 | Author: Rwigamba Irakoze Corban id:20251SEN254
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE trg_support_pkg AS
    -- Error-code constants (rules R1 to R11)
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
    FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
    -- private flag: can only be changed through set_maintenance_mode (rule R10)
    g_maintenance BOOLEAN := FALSE;

    -- private function: standard text for each error code
    FUNCTION get_message (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
            WHEN c_err_invalid_student    THEN 'Invalid student data'
            WHEN c_err_student_not_active THEN 'Student is not Active'
            WHEN c_err_course_full        THEN 'Course is full'
            WHEN c_err_invalid_score      THEN 'Invalid score'
            WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
            WHEN c_err_course_in_use      THEN 'Course still has enrollments'
            WHEN c_err_capacity_too_low   THEN 'Capacity is below current Active enrollments'
            WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
            WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
            ELSE 'Unknown error'
        END;
    END get_message;

    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        RAISE_APPLICATION_ERROR(p_code,
            get_message(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
    END raise_error;

    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance := p_on;
    END set_maintenance_mode;

    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance;
    END is_maintenance_mode;
END trg_support_pkg;
/

-- Test: two codes, each in its own inner block, SQLCODE must equal the constant passed
BEGIN
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE || ' | SQLERRM: ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                                      THEN 'PASS' ELSE 'FAIL' END);
    END;
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE || ' | SQLERRM: ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_score
                                      THEN 'PASS' ELSE 'FAIL' END);
    END;
END;
/

-- Test: maintenance mode starts FALSE, then switch it on and off
BEGIN
    DBMS_OUTPUT.PUT_LINE('Start: ' || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After TRUE: ' || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After FALSE: ' || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/

-- Test: the Assignment 5 helpers still work (adjust the calls to your own signatures)
-- SELECT reg_util_pkg.letter_grade(87.5) FROM dual;