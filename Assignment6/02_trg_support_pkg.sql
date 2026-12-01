
-- ============================================================
-- Triggers
-- Phase 1: Trigger Support Package
-- ============================================================

SET SERVEROUTPUT ON;

-- ============================================================
-- PACKAGE SPECIFICATION
-- Public error codes and procedures
-- ============================================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS

    -- Error codes used by the registrar triggers
    c_err_invalid_student   CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full       CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score     CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change      CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use     CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low  CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode  CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low       CONSTANT PLS_INTEGER := -20109;

    -- Raise a standard application error with optional details
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Switch maintenance mode on or off
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    );

    -- Check whether maintenance mode is active
    FUNCTION is_maintenance_mode
    RETURN BOOLEAN;

END trg_support_pkg;
/

SHOW ERRORS PACKAGE trg_support_pkg;


-- ============================================================
-- PACKAGE BODY
-- Private error message function and maintenance flag
-- ============================================================

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    -- Private maintenance flag
    g_maintenance_mode BOOLEAN := FALSE;

    -- Return the standard message for each error code
    FUNCTION error_message(
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2
    IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student data';

            WHEN c_err_student_not_active THEN
                RETURN 'Student is not Active';

            WHEN c_err_course_full THEN
                RETURN 'Course is full';

            WHEN c_err_invalid_score THEN
                RETURN 'Score must be between 0 and 100';

            WHEN c_err_grade_change THEN
                RETURN 'Grade cannot be changed without changing the score';

            WHEN c_err_course_in_use THEN
                RETURN 'Course cannot be deleted because it has enrollments';

            WHEN c_err_capacity_too_low THEN
                RETURN 'Course capacity cannot be lower than active enrollments';

            WHEN c_err_maintenance_mode THEN
                RETURN 'Registrar is currently in maintenance mode';

            WHEN c_err_gpa_too_low THEN
                RETURN 'GPA is too low for this course';

            ELSE
                RETURN 'Unknown registrar error';
        END CASE;
    END error_message;


    -- Raise the application error
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
        v_message VARCHAR2(2000);
    BEGIN
        v_message := error_message(p_code);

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
        g_maintenance_mode := p_on;

        IF p_on THEN
            DBMS_OUTPUT.PUT_LINE('Maintenance mode: ON');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Maintenance mode: OFF');
        END IF;
    END set_maintenance_mode;


    -- Return the current maintenance mode
    FUNCTION is_maintenance_mode
    RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

SHOW ERRORS PACKAGE BODY trg_support_pkg;


-- ============================================================
-- VERIFY PACKAGE STATUS
-- ============================================================

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_name = 'TRG_SUPPORT_PKG'
ORDER BY object_type;


-- ============================================================
-- TEST 1: INVALID STUDENT ERROR
-- ============================================================

DECLARE
    v_code NUMBER;
BEGIN
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Testing invalid student'
        );

    EXCEPTION
        WHEN OTHERS THEN
            v_code := SQLCODE;

            DBMS_OUTPUT.PUT_LINE(
                'Test 1 SQLCODE: ' || v_code
            );

            DBMS_OUTPUT.PUT_LINE(SQLERRM);

            IF v_code = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('TEST 1: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('TEST 1: FAIL');
            END IF;
    END;
END;
/


-- ============================================================
-- TEST 2: COURSE FULL ERROR
-- ============================================================

DECLARE
    v_code NUMBER;
BEGIN
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'Testing course capacity'
        );

    EXCEPTION
        WHEN OTHERS THEN
            v_code := SQLCODE;

            DBMS_OUTPUT.PUT_LINE(
                'Test 2 SQLCODE: ' || v_code
            );

            DBMS_OUTPUT.PUT_LINE(SQLERRM);

            IF v_code = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('TEST 2: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('TEST 2: FAIL');
            END IF;
    END;
END;
/


-- ============================================================
-- TEST 3: REUSE ASSIGNMENT 5 UTILITY FUNCTIONS
-- ============================================================

SELECT
    reg_util_pkg.letter_grade(95) AS grade_test,
    reg_util_pkg.round_score(87.3) AS rounded_score
FROM dual;


-- ============================================================
-- TEST 4: MAINTENANCE MODE
-- ============================================================

BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance mode is ON');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Maintenance mode is OFF');
    END IF;

    trg_support_pkg.set_maintenance_mode(TRUE);

    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('Maintenance check: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Maintenance check: FAIL');
    END IF;

    trg_support_pkg.set_maintenance_mode(FALSE);
END;
/

-- ============================================================
-- END OF PHASE 1
-- ============================================================
