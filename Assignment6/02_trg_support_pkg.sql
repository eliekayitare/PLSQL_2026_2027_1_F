
-- =====================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- Course: INSY 8311 - Database Development with PL/SQL
-- Assignment 6: Guarding the Registrar Data - Triggers
-- Phase 1: Trigger Support Package
-- Student Name: Umuhire Sangwa Thania
-- Student ID: 29314
-- File: 02_trg_support_pkg.sql
-- =====================================================


-- =====================================================
-- 1.1 PACKAGE SPECIFICATION
-- Purpose: Define error codes and maintenance procedures.
-- Rules: R1, R3, R4, R5, R6, R9, R10, R11
-- =====================================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS

    -- Error code constants
    c_err_invalid_student CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low CONSTANT PLS_INTEGER := -20109;

    -- Raise a standard error
    PROCEDURE raise_error(
        p_code IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Control maintenance mode
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    );

    -- Check maintenance mode
    FUNCTION is_maintenance_mode
    RETURN BOOLEAN;

END trg_support_pkg;
/


-- =====================================================
-- 1.2 PACKAGE BODY
-- Purpose: Implement error messages and maintenance mode.
-- =====================================================

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private maintenance flag
    v_maintenance_mode BOOLEAN := FALSE;

    -- Private function for standard error messages
    FUNCTION get_error_message(
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2
    IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student information';

            WHEN c_err_student_not_active THEN
                RETURN 'Student is not active';

            WHEN c_err_course_full THEN
                RETURN 'Course is full';

            WHEN c_err_invalid_score THEN
                RETURN 'Invalid score';

            WHEN c_err_grade_change THEN
                RETURN 'Grade cannot be changed directly';

            WHEN c_err_course_in_use THEN
                RETURN 'Course has enrollments';

            WHEN c_err_capacity_too_low THEN
                RETURN 'Course capacity is too low';

            WHEN c_err_maintenance_mode THEN
                RETURN 'Enrollment maintenance mode is active';

            WHEN c_err_gpa_too_low THEN
                RETURN 'Student GPA is too low';

            ELSE
                RETURN 'Unknown registrar error';
        END CASE;
    END get_error_message;


    -- Public procedure for raising errors
    PROCEDURE raise_error(
        p_code IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
        v_message VARCHAR2(400);
    BEGIN
        v_message := get_error_message(p_code);

        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;


    -- Enable or disable maintenance mode
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    )
    IS
    BEGIN
        IF p_on IS NULL THEN
            v_maintenance_mode := FALSE;
        ELSE
            v_maintenance_mode := p_on;
        END IF;
    END set_maintenance_mode;


    -- Return current maintenance mode
    FUNCTION is_maintenance_mode
    RETURN BOOLEAN
    IS
    BEGIN
        RETURN v_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/


-- =====================================================
-- 1.3 TEST ERROR HANDLING
-- Purpose: Check two error codes and messages.
-- =====================================================

SET SERVEROUTPUT ON;

DECLARE
    v_expected PLS_INTEGER;
BEGIN

    -- Test 1: Invalid student
    v_expected := trg_support_pkg.c_err_invalid_student;

    BEGIN
        trg_support_pkg.raise_error(
            v_expected,
            'Invalid email address'
        );

        DBMS_OUTPUT.PUT_LINE('Test 1: FAIL');

    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'Test 1 SQLCODE: ' || SQLCODE
            );

            DBMS_OUTPUT.PUT_LINE(
                'Test 1 SQLERRM: ' || SQLERRM
            );

            IF SQLCODE = v_expected THEN
                DBMS_OUTPUT.PUT_LINE('Test 1: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 1: FAIL');
            END IF;
    END;


    -- Test 2: Course full
    v_expected := trg_support_pkg.c_err_course_full;

    BEGIN
        trg_support_pkg.raise_error(
            v_expected,
            'CS202 has no available seats'
        );

        DBMS_OUTPUT.PUT_LINE('Test 2: FAIL');

    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'Test 2 SQLCODE: ' || SQLCODE
            );

            DBMS_OUTPUT.PUT_LINE(
                'Test 2 SQLERRM: ' || SQLERRM
            );

            IF SQLCODE = v_expected THEN
                DBMS_OUTPUT.PUT_LINE('Test 2: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 2: FAIL');
            END IF;
    END;

END;
/


-- =====================================================
-- 1.4 TEST MAINTENANCE MODE
-- Purpose: Check whether maintenance mode works.
-- =====================================================

BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);

    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance ON: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Maintenance ON: FAIL');
    END IF;

    trg_support_pkg.set_maintenance_mode(FALSE);

    IF NOT trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance OFF: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Maintenance OFF: FAIL');
    END IF;
END;
/


-- =====================================================
-- 1.5 TEST ASSIGNMENT 5 UTILITY FUNCTIONS
-- Purpose: Confirm existing utility functions work.
-- =====================================================

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Letter grade for 88: ' ||
        reg_util_pkg.letter_grade(88)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rounded score for 87.3: ' ||
        reg_util_pkg.round_score(87.3)
    );
END;
/


-- =====================================================
-- 1.6 VERIFY PACKAGE COMPILATION
-- =====================================================

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'TRG_SUPPORT_PKG'
ORDER BY object_type;


-- =====================================================
-- END OF PHASE 1
-- =====================================================
