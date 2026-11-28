SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: error codes, one standard
--           error format, and the maintenance-mode switch
-- Public  : c_err_* constants, raise_error, set_maintenance_mode,
--           is_maintenance_mode
-- Rules   : R1 to R11 (error codes), R10 (maintenance mode)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- One constant per error of the rules table
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Raises the error with the standard text of the code, then the detail
    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL);

    -- R10: switch maintenance mode on or off, and read it
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- Private flag: it can only be changed through set_maintenance_mode
    v_maintenance BOOLEAN := FALSE;

    -- -------------------------------------------
    -- FUNCTION: error_text (private)
    -- Purpose : the standard text of each error code
    -- Params  : p_code IN PLS_INTEGER
    -- Returns : VARCHAR2
    -- -------------------------------------------
    FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2
    IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student'
                   WHEN c_err_student_not_active THEN 'Student is not Active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed directly, change the score'
                   WHEN c_err_course_in_use      THEN 'Course is in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity is too low'
                   WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
                   WHEN c_err_gpa_too_low        THEN 'GPA is too low for this course'
                   ELSE 'Unexpected error'
               END;
    END error_text;

    -- -------------------------------------------
    -- PROCEDURE: raise_error
    -- Purpose : RAISE_APPLICATION_ERROR with the standard text and the detail
    --           e.g. ORA-20103: Course is full: CS202 has 25 of 25 seats taken
    -- Params  : p_code   IN PLS_INTEGER
    --           p_detail IN VARCHAR2 DEFAULT NULL
    -- -------------------------------------------
    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL)
    IS
    BEGIN
        RAISE_APPLICATION_ERROR(p_code,
            error_text(p_code)
            || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
    END raise_error;

    -- -------------------------------------------
    -- PROCEDURE: set_maintenance_mode
    -- Purpose : turns maintenance mode on (TRUE) or off (FALSE)
    -- Params  : p_on IN BOOLEAN
    -- -------------------------------------------
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN)
    IS
    BEGIN
        v_maintenance := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- -------------------------------------------
    -- FUNCTION: is_maintenance_mode
    -- Purpose : tells whether maintenance mode is on
    -- Returns : BOOLEAN
    -- -------------------------------------------
    FUNCTION is_maintenance_mode RETURN BOOLEAN
    IS
    BEGIN
        RETURN v_maintenance;
    END is_maintenance_mode;

END trg_support_pkg;
/

-- -------------------------------------------
-- Test 1: raise_error with two different codes.
-- Each call is in its own inner block, and SQLCODE must equal the constant.
-- -------------------------------------------
BEGIN
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE : ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM : ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('PASS: c_err_course_full');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: c_err_course_full');
            END IF;
    END;

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE : ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM : ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('PASS: c_err_invalid_score');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL: c_err_invalid_score');
            END IF;
    END;
END;
/

-- -------------------------------------------
-- Test 2: maintenance mode starts OFF, can be switched, and goes back OFF
-- -------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('At the start      : '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After set TRUE    : '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After set FALSE   : '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/

-- -------------------------------------------
-- Test 3: the Assignment 5 helpers still give the right values
-- -------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3)  || '  (expected 87.5)');
    DBMS_OUTPUT.PUT_LINE('round_score(72.2)  = ' || reg_util_pkg.round_score(72.2)  || '  (expected 72)');
    DBMS_OUTPUT.PUT_LINE('letter_grade(90)   = ' || reg_util_pkg.letter_grade(90)   || '  (expected A)');
    DBMS_OUTPUT.PUT_LINE('letter_grade(79.5) = ' || reg_util_pkg.letter_grade(79.5) || '  (expected C)');
    DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5) || '  (expected F)');
    DBMS_OUTPUT.PUT_LINE('letter_grade(NULL) = ' || NVL(reg_util_pkg.letter_grade(NULL), '(null)') || '  (expected null)');
END;
/

-- Check that the package compiled
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG'
ORDER  BY object_type;