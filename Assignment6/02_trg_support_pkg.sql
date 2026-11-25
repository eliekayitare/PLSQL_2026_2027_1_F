-- ============================================
-- Package: TRG_SUPPORT_PKG
-- Purpose: Provides trigger error handling and
--          maintenance mode management.
-- Public elements: Error constants,
--                  RAISE_ERROR,
--                  SET_MAINTENANCE_MODE,
--                  IS_MAINTENANCE_MODE.
-- Author: SHEJA SANDRA
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS

    -- Error codes for assignment rules
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Raises an application error
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Turns maintenance mode ON or OFF
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    );

    -- Checks whether maintenance mode is active
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'TRG_SUPPORT_PKG';


CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Stores the current maintenance mode.
    -- FALSE means OFF; TRUE means ON.
    g_maintenance_mode BOOLEAN := FALSE;

    -- Returns the standard error message for each error code.
    FUNCTION error_message(
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2 IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student information';
            WHEN c_err_student_not_active THEN
                RETURN 'Student is not active';
            WHEN c_err_course_full THEN
                RETURN 'Course capacity exceeded';
            WHEN c_err_invalid_score THEN
                RETURN 'Invalid score';
            WHEN c_err_grade_change THEN
                RETURN 'Grade cannot be changed without changing score';
            WHEN c_err_course_in_use THEN
                RETURN 'Course has existing enrollments';
            WHEN c_err_capacity_too_low THEN
                RETURN 'Course capacity is below active enrollment count';
            WHEN c_err_maintenance_mode THEN
                RETURN 'Enrollment changes are blocked during maintenance';
            WHEN c_err_gpa_too_low THEN
                RETURN 'GPA is too low for a 500-level course';
            ELSE
                RETURN 'Unknown application error';
        END CASE;
    END error_message;


    -- Raises the requested application error.
    -- Parameters: p_code = error number;
    --             p_detail = optional additional information.
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
        v_message VARCHAR2(2000);
    BEGIN
        v_message := error_message(p_code);

        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;


    -- Turns maintenance mode ON or OFF.
    -- Parameter: p_on = TRUE for ON, FALSE for OFF.
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    ) IS
    BEGIN
        g_maintenance_mode := p_on;
    END set_maintenance_mode;


    -- Returns TRUE when maintenance mode is ON.
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'TRG_SUPPORT_PKG';

SET SERVEROUTPUT ON;

BEGIN
    -- Test 1: Invalid student error
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Testing invalid student'
        );

        DBMS_OUTPUT.PUT_LINE('FAIL: Test 1 did not raise an error');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('PASS: Test 1 - Invalid student error works');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: Test 1 - Unexpected error: ' || SQLERRM);
            END IF;
    END;

    -- Test 2: Student not active error
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Testing inactive student'
        );

        DBMS_OUTPUT.PUT_LINE('FAIL: Test 2 did not raise an error');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('PASS: Test 2 - Student not active error works');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: Test 2 - Unexpected error: ' || SQLERRM);
            END IF;
    END;
END;
/


SET SERVEROUTPUT ON;

BEGIN
    -- Test 1: Check the initial state
    IF trg_support_pkg.is_maintenance_mode() = FALSE THEN
        DBMS_OUTPUT.PUT_LINE('PASS: Maintenance mode is initially OFF');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL: Maintenance mode should be OFF');
    END IF;

    -- Test 2: Turn maintenance mode ON
    trg_support_pkg.set_maintenance_mode(TRUE);

    IF trg_support_pkg.is_maintenance_mode() = TRUE THEN
        DBMS_OUTPUT.PUT_LINE('PASS: Maintenance mode turned ON');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL: Maintenance mode did not turn ON');
    END IF;

    -- Test 3: Turn maintenance mode OFF
    trg_support_pkg.set_maintenance_mode(FALSE);

    IF trg_support_pkg.is_maintenance_mode() = FALSE THEN
        DBMS_OUTPUT.PUT_LINE('PASS: Maintenance mode turned OFF');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL: Maintenance mode did not turn OFF');
    END IF;
END;
/

SELECT text
FROM user_source
WHERE name = 'REG_UTIL_PKG'
  AND type = 'PACKAGE'
ORDER BY line;

SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Testing LETTER_GRADE ---');

    DBMS_OUTPUT.PUT_LINE('Score 95: ' ||
        reg_util_pkg.letter_grade(95));

    DBMS_OUTPUT.PUT_LINE('Score 85: ' ||
        reg_util_pkg.letter_grade(85));

    DBMS_OUTPUT.PUT_LINE('Score 75: ' ||
        reg_util_pkg.letter_grade(75));

    DBMS_OUTPUT.PUT_LINE('Score 65: ' ||
        reg_util_pkg.letter_grade(65));

    DBMS_OUTPUT.PUT_LINE('Score 55: ' ||
        reg_util_pkg.letter_grade(55));


    DBMS_OUTPUT.PUT_LINE('--- Testing ROUND_SCORE ---');

    DBMS_OUTPUT.PUT_LINE('Score 87.3: ' ||
        reg_util_pkg.round_score(87.3));

    DBMS_OUTPUT.PUT_LINE('Score 87.2: ' ||
        reg_util_pkg.round_score(87.2));

    DBMS_OUTPUT.PUT_LINE('Score 92.8: ' ||
        reg_util_pkg.round_score(92.8));

END;
/
