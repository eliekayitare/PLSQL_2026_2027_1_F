-- ===========================================
-- SCRIPT  : 02_trg_support_pkg.sql
-- Phase   : 1 - Trigger support package
-- Purpose : one home for the trigger error codes, the standard error
--           message format and the R10 maintenance flag
-- Objects : package TRG_SUPPORT_PKG (specification and body)
-- Rules   : R1-R11 (error codes), R10 (maintenance mode)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- There is no COMMIT or ROLLBACK anywhere in this package. A trigger
-- must never finish the caller's transaction.
--
-- The maintenance flag is a private package variable, initialised to
-- FALSE. It can only be changed through set_maintenance_mode, so a
-- caller cannot write the flag directly.
--
-- Requires the A6 aliases letter_grade and round_score in
-- Assignment5/03_reg_util_pkg.sql (thin wrappers over fn_letter_grade
-- and fn_round_score).
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF


-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : trigger error codes, standard messages and maintenance
--           mode (R1-R11)
-- Public  : c_err_invalid_student, c_err_student_not_active,
--           c_err_course_full, c_err_invalid_score,
--           c_err_grade_change, c_err_course_in_use,
--           c_err_capacity_too_low, c_err_maintenance_mode,
--           c_err_gpa_too_low, c_status_dropped,
--           raise_error, set_maintenance_mode, is_maintenance_mode
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- One constant per rule error (brief section 1).
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;  -- R1
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;  -- R3
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;  -- R4
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;  -- R5
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;  -- R6
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;  -- R9
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;  -- R9
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;  -- R10
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;  -- R11

    -- Status written by the R8 cascade. Keeping it here avoids a
    -- hard-coded 'Dropped' in the trigger body.
    c_status_dropped         CONSTANT VARCHAR2(20) := 'Dropped';

    -- Raises RAISE_APPLICATION_ERROR with the standard text for p_code,
    -- followed by p_detail when one is supplied.
    PROCEDURE raise_error (
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL);

    -- The only way to change the private maintenance flag (R10).
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

    -- Read by trg_enrollments_maintenance.
    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/


CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- Private: the flag itself. Declared before the first subprogram
    -- body because a package body declaration section cannot be
    -- interrupted by one. Initialised to FALSE and unreachable
    -- except through the two public routines below.
    g_maintenance_mode BOOLEAN := FALSE;

    -- Private: the single source of the standard error text.
    -- Not declared in the specification, so callers cannot use it.
    FUNCTION message_for (p_code IN PLS_INTEGER)
        RETURN VARCHAR2
    IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not Active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed without a score change'
                   WHEN c_err_course_in_use      THEN 'Course still has enrollments'
                   WHEN c_err_capacity_too_low   THEN 'max_students is below the current Active enrollments'
                   WHEN c_err_maintenance_mode   THEN 'ENROLLMENTS is in maintenance mode'
                   WHEN c_err_gpa_too_low        THEN 'GPA is below the 500-level minimum'
                   ELSE 'Trigger rule violation'
               END;
    END message_for;

    -- ---------------------------------------
    -- Purpose : raises the standard trigger error for one rule
    -- Params  : p_code   IN PLS_INTEGER (one of the constants above)
    --           p_detail IN VARCHAR2 (optional context)
    -- Rules   : R1-R11
    -- ---------------------------------------
    PROCEDURE raise_error (
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
        v_message VARCHAR2(500);
    BEGIN
        v_message := message_for(p_code);

        IF p_detail IS NOT NULL AND LENGTH(TRIM(p_detail)) > 0 THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;

    -- ---------------------------------------
    -- Purpose : switches R10 maintenance mode on or off
    -- Params  : p_on IN BOOLEAN
    -- Rules   : R10
    -- ---------------------------------------
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN)
    IS
    BEGIN
        g_maintenance_mode := p_on;
    END set_maintenance_mode;

    -- ---------------------------------------
    -- Purpose : reports the private maintenance flag
    -- Returns : TRUE when maintenance mode is on
    -- Rules   : R10
    -- ---------------------------------------
    FUNCTION is_maintenance_mode
        RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/


-- ---------------------------------------------------------------
-- Phase 1 tests: two different codes, each in its own inner block.
-- SQLCODE must equal the constant that was passed.
-- ---------------------------------------------------------------
BEGIN
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'e-mail jane.doe-at-email has no @');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Test 1 SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('Test 1: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 1: FAIL (expected ' ||
                                     trg_support_pkg.c_err_invalid_student || ')');
            END IF;
    END;

    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Test 2 SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('Test 2: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 2: FAIL (expected ' ||
                                     trg_support_pkg.c_err_course_full || ')');
            END IF;
    END;

    DBMS_OUTPUT.PUT_LINE('Maintenance initially = ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);

    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After set TRUE        = ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);

    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After set FALSE       = ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/


-- The Assignment 5 functions and the two brief-compatible aliases.
BEGIN
    DBMS_OUTPUT.PUT_LINE('letter_grade(90)      = ' || reg_util_pkg.letter_grade(90));
    DBMS_OUTPUT.PUT_LINE('letter_grade(59.5)    = ' || reg_util_pkg.letter_grade(59.5));
    DBMS_OUTPUT.PUT_LINE('letter_grade(NULL)    = ' || NVL(reg_util_pkg.letter_grade(NULL), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('round_score(87.3)     = ' || reg_util_pkg.round_score(87.3));
    DBMS_OUTPUT.PUT_LINE('round_score(91.2)     = ' || reg_util_pkg.round_score(91.2));
    DBMS_OUTPUT.PUT_LINE('round_score(NULL)     = ' || NVL(TO_CHAR(reg_util_pkg.round_score(NULL)), 'NULL'));
END;
/


-- Both package positions must be VALID and there must be no errors.
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG'
ORDER  BY object_type;

SELECT COUNT(*) AS compile_errors
FROM   user_errors
WHERE  name = 'TRG_SUPPORT_PKG';