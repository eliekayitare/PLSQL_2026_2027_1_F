-- =====================================================
-- ASSIGNMENT 6
-- PHASE 1: TRIGGER SUPPORT PACKAGE
-- File: 02_trg_support_pkg.sql
-- Author: Kirenga Aime Jules | ID: 27345
-- =====================================================


-- =====================================================
-- PART 1: PACKAGE SPECIFICATION
-- =====================================================

CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- Error-code constants
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    -- Standard error procedure
    PROCEDURE raise_error(
        p_code IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    -- Maintenance mode procedure
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    );

    -- Maintenance mode function
    FUNCTION is_maintenance_mode
    RETURN BOOLEAN;

END trg_support_pkg;
/

SHOW ERRORS PACKAGE trg_support_pkg;


-- =====================================================
-- PART 2: PACKAGE BODY
-- Purpose: Implements standard errors and maintenance
--          mode controls.
-- Author: Kirenga Aime Jules | ID: 27345
-- =====================================================

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- Private maintenance mode variable
    g_maintenance_mode BOOLEAN := FALSE;


    -- Private function: Returns standard error messages
    FUNCTION get_error_message(
        p_code IN PLS_INTEGER
    )
    RETURN VARCHAR2
    IS
        v_message VARCHAR2(4000);
    BEGIN

        CASE p_code

            WHEN c_err_invalid_student THEN
                v_message := 'Invalid student';

            WHEN c_err_student_not_active THEN
                v_message := 'Student is not active';

            WHEN c_err_course_full THEN
                v_message := 'Course is full';

            WHEN c_err_invalid_score THEN
                v_message := 'Invalid score';

            WHEN c_err_grade_change THEN
                v_message := 'Grade change not allowed';

            WHEN c_err_course_in_use THEN
                v_message := 'Course is in use';

            WHEN c_err_capacity_too_low THEN
                v_message := 'Course capacity is too low';

            WHEN c_err_maintenance_mode THEN
                v_message := 'System is in maintenance mode';

            WHEN c_err_gpa_too_low THEN
                v_message := 'GPA is too low';

            ELSE
                v_message := 'Unknown application error';

        END CASE;

        RETURN v_message;

    END get_error_message;


    -- Public procedure: Raises standard application errors
    PROCEDURE raise_error(
        p_code IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
        v_message VARCHAR2(4000);
    BEGIN

        v_message := get_error_message(p_code);

        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);

    END raise_error;


    -- Public procedure: Changes maintenance mode
    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    )
    IS
    BEGIN
        g_maintenance_mode := p_on;
    END set_maintenance_mode;


    -- Public function: Checks maintenance mode
    FUNCTION is_maintenance_mode
    RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;


END trg_support_pkg;
/

SHOW ERRORS PACKAGE BODY trg_support_pkg;


-- =====================================================
-- PART 3: ASSIGNMENT 5 UTILITY FUNCTION TESTS
-- Purpose: Verify existing utility functions.
-- Author: Kirenga Aime Jules | ID: 27345
-- =====================================================

SET SERVEROUTPUT ON;


-- TEST 1: Letter grade function

DECLARE
    v_grade VARCHAR2(2);
BEGIN

    v_grade := reg_util_pkg.letter_grade(95);

    DBMS_OUTPUT.PUT_LINE(
        'Letter grade for 95: ' || v_grade
    );

    IF v_grade = 'A' THEN
        DBMS_OUTPUT.PUT_LINE('LETTER GRADE TEST: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('LETTER GRADE TEST: FAIL');
    END IF;

END;
/


-- TEST 2: Round score function

DECLARE
    v_score NUMBER := 87.3;
    v_rounded_score NUMBER;
BEGIN

    v_rounded_score := reg_util_pkg.round_score(v_score);

    DBMS_OUTPUT.PUT_LINE(
        'Original score: ' || v_score
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rounded score: ' || v_rounded_score
    );

    IF v_rounded_score = 87.5 THEN
        DBMS_OUTPUT.PUT_LINE('ROUND SCORE TEST: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ROUND SCORE TEST: FAIL');
    END IF;

END;
/


-- =====================================================
-- PART 4: ERROR HANDLING TESTS
-- Purpose: Test two different application error codes.
-- Author: Kirenga Aime Jules | ID: 27345
-- =====================================================

SET SERVEROUTPUT ON;

DECLARE
BEGIN

    -- TEST 1: Invalid student error
    BEGIN

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Testing invalid student error'
        );

    EXCEPTION
        WHEN OTHERS THEN

            DBMS_OUTPUT.PUT_LINE(
                'TEST 1 SQLCODE: ' || SQLCODE
            );

            DBMS_OUTPUT.PUT_LINE(
                'TEST 1 SQLERRM: ' || SQLERRM
            );

            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('TEST 1: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('TEST 1: FAIL');
            END IF;

    END;


    -- TEST 2: Course full error
    BEGIN

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'Testing course full error'
        );

    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'TEST 2 SQLCODE: ' || SQLCODE
            );

            DBMS_OUTPUT.PUT_LINE(
                'TEST 2 SQLERRM: ' || SQLERRM
            );

            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('TEST 2: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('TEST 2: FAIL');
            END IF;

    END;

END;
/


-- =====================================================
-- PART 5: MAINTENANCE MODE TEST
-- Purpose: Verify ON and OFF functionality.
-- Author: Kirenga Aime Jules | ID: 27345
-- =====================================================

SET SERVEROUTPUT ON;

BEGIN

    -- Test maintenance mode ON
    trg_support_pkg.set_maintenance_mode(TRUE);

    IF trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('MAINTENANCE MODE ON: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('MAINTENANCE MODE ON: FAIL');
    END IF;


    -- Test maintenance mode OFF
    trg_support_pkg.set_maintenance_mode(FALSE);

    IF NOT trg_support_pkg.is_maintenance_mode THEN
        DBMS_OUTPUT.PUT_LINE('MAINTENANCE MODE OFF: PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('MAINTENANCE MODE OFF: FAIL');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'MAINTENANCE MODE RESTORED TO OFF'
    );

END;
/


-- =====================================================
-- PART 6: PACKAGE VALIDATION
-- =====================================================

SELECT
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME = 'TRG_SUPPORT_PKG'
ORDER BY OBJECT_TYPE;


-- Display package specification source

SELECT
    TEXT
FROM USER_SOURCE
WHERE NAME = 'TRG_SUPPORT_PKG'
  AND TYPE = 'PACKAGE'
ORDER BY LINE;
