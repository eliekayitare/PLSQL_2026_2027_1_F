SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 60

CREATE OR REPLACE PACKAGE trg_support_pkg AS

    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    g_maintenance BOOLEAN := FALSE;

    FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed on its own'
                   WHEN c_err_course_in_use      THEN 'Course is in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity is too low'
                   WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
                   WHEN c_err_gpa_too_low        THEN 'GPA is too low for this course'
                   ELSE 'Registrar error'
               END;
    END error_text;

    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        RAISE_APPLICATION_ERROR(p_code,
            SUBSTR(error_text(p_code)
                   || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END,
                   1, 2000));
    END raise_error;

    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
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

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG'
ORDER  BY object_type;

BEGIN
    DBMS_OUTPUT.PUT_LINE('Test 1: c_err_course_full');
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL');
            END IF;
    END;

    DBMS_OUTPUT.PUT_LINE('Test 2: c_err_gpa_too_low');
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'GPA 2.5 is below 3.0 for CS501');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL');
            END IF;
    END;
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('Maintenance mode at start        : ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After set_maintenance_mode(TRUE) : ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After set_maintenance_mode(FALSE): ' ||
        CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/

COLUMN grade_95       FORMAT A9
COLUMN grade_89_5     FORMAT A11
COLUMN grade_55       FORMAT A9
COLUMN grade_null     FORMAT A11
COLUMN rounded_87_3   FORMAT 999.9
COLUMN rounded_87_2   FORMAT 999.9

SELECT reg_util_pkg.letter_grade(95)    AS grade_95,
       reg_util_pkg.letter_grade(89.5)  AS grade_89_5,
       reg_util_pkg.letter_grade(55)    AS grade_55,
       reg_util_pkg.letter_grade(NULL)  AS grade_null,
       reg_util_pkg.round_score(87.3)   AS rounded_87_3,
       reg_util_pkg.round_score(87.2)   AS rounded_87_2
FROM   dual;
