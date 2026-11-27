-- ============================================================================
-- SCRIPT: 02_trg_support_pkg.sql
-- PHASE : Phase 1 - Error codes and maintenance mode
-- ============================================================================

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: one error code per rule,
--           one procedure that raises every error in the same format,
--           the maintenance-mode switch (R10) and the student
--           status values used by the triggers
-- Public  : c_err_invalid_student .. c_err_gpa_too_low (9 constants),
--           c_status_inactive, c_status_suspended, c_status_graduated,
--           c_status_dropped,
--           raise_error, set_maintenance_mode, is_maintenance_mode
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- error codes (one per error in the rules table)
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;   -- R1
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;   -- R3
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;   -- R4
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;   -- R5
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;   -- R6
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;   -- R9
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;   -- R9
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;   -- R10
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;   -- R11

    -- status values used by the triggers
    -- ('Active' already exists in reg_constants_pkg, so it is not repeated here)
    c_status_inactive        CONSTANT VARCHAR2(20) := 'Inactive';
    c_status_suspended       CONSTANT VARCHAR2(20) := 'Suspended';
    c_status_graduated       CONSTANT VARCHAR2(20) := 'Graduated';
    c_status_dropped         CONSTANT VARCHAR2(20) := 'Dropped';

    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- private flag for R10: can only be changed with set_maintenance_mode
    g_maintenance BOOLEAN := FALSE;

    -- ========================================================================
    -- FUNCTION: error_text (private)
    -- Purpose : standard text for each error code
    -- Params  : p_code IN PLS_INTEGER
    -- Returns : the message text
    -- ========================================================================
    FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student    THEN RETURN 'Invalid student data';
            WHEN c_err_student_not_active THEN RETURN 'Student is not active';
            WHEN c_err_course_full        THEN RETURN 'Course is full';
            WHEN c_err_invalid_score      THEN RETURN 'Invalid score';
            WHEN c_err_grade_change       THEN RETURN 'Grade cannot be changed without the score';
            WHEN c_err_course_in_use      THEN RETURN 'Course still has enrollments';
            WHEN c_err_capacity_too_low   THEN RETURN 'Capacity is too low';
            WHEN c_err_maintenance_mode   THEN RETURN 'Maintenance mode is on';
            WHEN c_err_gpa_too_low        THEN RETURN 'GPA too low for this course';
            ELSE RETURN 'Registrar error';
        END CASE;
    END error_text;

    -- ========================================================================
    -- PROCEDURE: raise_error
    -- Purpose  : raises the error with the standard text plus the detail,
    --            e.g. ORA-20103: Course is full: ENG101 ...
    -- Params   : p_code   IN PLS_INTEGER (one of the c_err_ constants)
    --            p_detail IN VARCHAR2 DEFAULT NULL
    -- Rules    : all error rules (R1, R3-R6, R9-R11)
    -- ========================================================================
    PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                          p_detail IN VARCHAR2 DEFAULT NULL) IS
        v_message VARCHAR2(2000);
    BEGIN
        v_message := error_text(p_code);

        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;

    -- ========================================================================
    -- PROCEDURE: set_maintenance_mode
    -- Purpose  : switches maintenance mode on or off for this session
    -- Params   : p_on IN BOOLEAN (NULL is treated as FALSE)
    -- Rules    : R10
    -- ========================================================================
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- ========================================================================
    -- FUNCTION: is_maintenance_mode
    -- Purpose : tells the triggers if maintenance mode is on
    -- Returns : TRUE or FALSE
    -- Rules   : R10
    -- ========================================================================
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- ============================================================================
-- Test of the package (before any trigger exists)
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;
BEGIN
    -- test 1: course full
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE equals c_err_course_full');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL');
            END IF;
    END;

    -- test 2: GPA too low
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'CS501 needs a GPA of 3.0');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE equals c_err_gpa_too_low');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL');
            END IF;
    END;

    -- maintenance mode switch
    trg_support_pkg.set_maintenance_mode(TRUE);
    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance mode ON  : PASS');
    END IF;
    trg_support_pkg.set_maintenance_mode(FALSE);
    IF NOT trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance mode OFF : PASS');
    END IF;

    -- the Assignment 5 functions still work
    DBMS_OUTPUT.PUT_LINE('letter_grade(85)   = ' || reg_util_pkg.letter_grade(85));
    DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5));
    DBMS_OUTPUT.PUT_LINE('letter_grade(NULL) = ' || NVL(reg_util_pkg.letter_grade(NULL), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('round_score(72.74) = ' || reg_util_pkg.round_score(72.74));
END;
/
