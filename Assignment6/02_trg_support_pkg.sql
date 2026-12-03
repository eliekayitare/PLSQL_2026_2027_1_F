-- ==========================================================
-- FILE   : 02_trg_support_pkg.sql
-- Phase  : 1 (trg_support_pkg: error codes and maintenance mode)
-- Author : Nurssah Ufitinema | ID: 29584
-- ==========================================================

SET SERVEROUTPUT ON;

-- ===========================================
-- PACKAGE : trg_support_pkg (specification)
-- Purpose : error codes, raise_error and maintenance mode
-- Phase : 1
-- Rules : R1 to R11 (error codes), R10 (maintenance mode)
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg AS

--One constant for each error in the rules table.
--Triggers use these names, they never type the numbers.
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;  -- R1
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;  -- R3
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;  -- R4
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;  -- R5
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;  -- R6
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;  -- R9
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;  -- R9
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;  -- R10
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;  -- R11

----Raises the error with the standard text for the code,
--followed by the detail (the detail is optional).
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

----The Registrar switches maintenance mode on or off here.
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

----Returns TRUE when maintenance mode is on.
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

----===========================================
----PACKAGE : trg_support_pkg (body)
----Purpose : private error texts, raise_error and the maintenance flag
----Phase : 1
----Rules : R1 to R11 (error codes), R10 (maintenance mode)
----Author : Nurssah Ufitinema | ID: 29584
----===========================================
CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

----Private flag for maintenance mode, it starts as FALSE.
----It is not in the specification, so nobody can change it
----directly, only through set_maintenance_mode.
    g_maintenance_mode BOOLEAN := FALSE;

----Private function, returns the standard text of each error code.
    FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
----CASE picks the text that matches the code.
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
                   WHEN c_err_course_in_use      THEN 'Course is in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity is too low'
                   WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
                   WHEN c_err_gpa_too_low        THEN 'GPA is too low'
                   ELSE 'Unknown error'
               END;
    END error_text;

-----Public procedure, raises the error in one standard format.
    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
    BEGIN
----With a detail the message is "text: detail",
----without a detail the message is only "text".
----Oracle adds the "ORA-2010x: " part by itself when
----the message is shown.
        IF p_detail IS NULL THEN
            RAISE_APPLICATION_ERROR(p_code, error_text(p_code));
        ELSE
            RAISE_APPLICATION_ERROR(p_code, error_text(p_code) || ': ' || p_detail);
        END IF;
    END raise_error;

-----Public procedure, changes the private flag.
    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
    BEGIN
----NVL makes a NULL value count as FALSE,
----so the flag is always TRUE or FALSE.
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

----Public function, only reads the private flag.
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

----Check that the package and its body compiled without errors.
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG'
ORDER BY object_type;

----===========================================
-----TESTS for Phase 1 (before any trigger exists)
-----===========================================

----Test 1: raise_error with a detail, code c_err_course_full
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 1: course full ---');
BEGIN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
EXCEPTION
WHEN OTHERS THEN
----Print what Oracle gave us.
DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE);
DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
----SQLCODE must be the same as the constant we passed.
IF SQLCODE = trg_support_pkg.c_err_course_full THEN
DBMS_OUTPUT.PUT_LINE('PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('FAIL');
END IF;
END;
END;
/

----Test 2: raise_error with another code and no detail
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 2: invalid score (no detail) ---');
BEGIN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE);
DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
DBMS_OUTPUT.PUT_LINE('PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('FAIL');
END IF;
END;
END;
/

----Test 3: maintenance mode (starts OFF, then ON, then OFF again)
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 3: maintenance mode ---');

----At the start the flag must be FALSE.
IF NOT trg_support_pkg.is_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('Start is OFF: PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('Start is OFF: FAIL');
END IF;
----Switch it on and check.
trg_support_pkg.set_maintenance_mode(TRUE);
IF trg_support_pkg.is_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('After TRUE is ON: PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('After TRUE is ON: FAIL');
END IF;

----Switch it off and check.
trg_support_pkg.set_maintenance_mode(FALSE);
IF NOT trg_support_pkg.is_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('After FALSE is OFF: PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('After FALSE is OFF: FAIL');
END IF;
END;
/

----Test 4: the Assignment 5 functions still work
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 4: reg_util_pkg ---');
    DBMS_OUTPUT.PUT_LINE('letter_grade(95)   = ' || reg_util_pkg.letter_grade(95));
    DBMS_OUTPUT.PUT_LINE('letter_grade(85)   = ' || reg_util_pkg.letter_grade(85));
    DBMS_OUTPUT.PUT_LINE('letter_grade(75)   = ' || reg_util_pkg.letter_grade(75));
    DBMS_OUTPUT.PUT_LINE('letter_grade(65)   = ' || reg_util_pkg.letter_grade(65));
    DBMS_OUTPUT.PUT_LINE('letter_grade(50)   = ' || reg_util_pkg.letter_grade(50));
    DBMS_OUTPUT.PUT_LINE('letter_grade(NULL) = ' || NVL(reg_util_pkg.letter_grade(NULL), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('round_score(87.8)  = ' || reg_util_pkg.round_score(87.8));
END;
/