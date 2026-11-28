/* NAMES: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 6
   */
   
SET SERVEROUTPUT ON;

-- TASK 1.1: PACKAGE SPECIFICATION
-- Purpose : Declare error constants and public methods

CREATE OR REPLACE PACKAGE trg_support_pkg AS

-- Error code constants

c_err_invalid_student  CONSTANT PLS_INTEGER := -20101;
c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
c_err_course_full      CONSTANT PLS_INTEGER := -20103;
c_err_invalid_score    CONSTANT PLS_INTEGER := -20104;
c_err_grade_change     CONSTANT PLS_INTEGER := -20105;
c_err_course_in_use    CONSTANT PLS_INTEGER := -20106;
c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
c_err_gpa_too_low      CONSTANT PLS_INTEGER := -20109;

-- Raise standardized application errors

PROCEDURE raise_error( p_code   IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);

-- Enable or disable maintenance mode
PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

-- Check maintenance mode status

FUNCTION is_maintenance_mode
RETURN BOOLEAN;

END trg_support_pkg;
/

-- TASK 1.2: PACKAGE BODY
-- Purpose : Implement error handling and maintenance mode

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

-- Private maintenance mode variable

g_maintenance_mode BOOLEAN := FALSE;

-- Private function for standard error messages

FUNCTION get_error_message(p_code IN PLS_INTEGER)RETURN VARCHAR2 IS
BEGIN
CASE p_code

WHEN c_err_invalid_student THEN
RETURN 'Invalid student information';

WHEN c_err_student_not_active THEN
RETURN 'Student is not Active';

WHEN c_err_course_full THEN
RETURN 'Course is full';

WHEN c_err_invalid_score THEN
RETURN 'Invalid score';

WHEN c_err_grade_change THEN
RETURN 'Grade cannot be changed independently';

WHEN c_err_course_in_use THEN
RETURN 'Course still has enrollments';

WHEN c_err_capacity_too_low THEN
RETURN 'Course capacity is below active enrollments';

WHEN c_err_maintenance_mode THEN
RETURN 'Registrar is in maintenance mode';

WHEN c_err_gpa_too_low THEN
RETURN 'Student GPA is below the required minimum';

ELSE
RETURN 'Unknown application error';
END CASE;

END get_error_message;


-- Public procedure for raising errors

PROCEDURE raise_error(p_code   IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL)IS
v_message VARCHAR2(4000);
BEGIN

v_message := get_error_message(p_code);
IF p_detail IS NOT NULL THEN
v_message := v_message || ': ' || p_detail;
END IF;
RAISE_APPLICATION_ERROR(p_code, v_message);
END raise_error;

-- Public procedure to control maintenance mode
PROCEDURE set_maintenance_mode(p_on IN BOOLEAN)IS
BEGIN
g_maintenance_mode := p_on;
END set_maintenance_mode;

-- Public function to check maintenance mode

FUNCTION is_maintenance_mode RETURN BOOLEAN IS
BEGIN
RETURN g_maintenance_mode;
END is_maintenance_mode;
END trg_support_pkg;
/

-- TASK 1.3: TEST ERROR HANDLING
-- Purpose : Test two different application errors

DECLARE
v_code PLS_INTEGER;
BEGIN
DBMS_OUTPUT.PUT_LINE('===== ERROR TEST 1 =====');
BEGIN
trg_support_pkg.raise_error( trg_support_pkg.c_err_invalid_student,'Student information is incorrect');
EXCEPTION
WHEN OTHERS THEN
v_code := SQLCODE;
DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || v_code);
DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
IF v_code = trg_support_pkg.c_err_invalid_student THEN
DBMS_OUTPUT.PUT_LINE('TEST 1 PASSED');
ELSE
DBMS_OUTPUT.PUT_LINE('TEST 1 FAILED');
END IF;
END;
DBMS_OUTPUT.PUT_LINE('===== ERROR TEST 2 =====');
BEGIN
trg_support_pkg.raise_error( trg_support_pkg.c_err_course_full,'CS202 has 25 of 25 seats taken');
EXCEPTION
WHEN OTHERS THEN
v_code := SQLCODE;
DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || v_code);
DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
IF v_code = trg_support_pkg.c_err_course_full THEN
DBMS_OUTPUT.PUT_LINE('TEST 2 PASSED');
ELSE
DBMS_OUTPUT.PUT_LINE('TEST 2 FAILED');
END IF;
END;
END;
/

-- TASK 1.4: TEST MAINTENANCE MODE
-- Purpose : Verify maintenance mode ON and OFF

BEGIN
-- Initially maintenance mode is OFF

IF NOT trg_support_pkg.is_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('Initial maintenance mode: OFF');
END IF;

-- Enable maintenance mode
trg_support_pkg.set_maintenance_mode(TRUE);
IF trg_support_pkg.is_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('Maintenance mode: ON');
END IF;
-- Disable maintenance mode
trg_support_pkg.set_maintenance_mode(FALSE);
IF NOT trg_support_pkg.is_maintenance_mode THEN
DBMS_OUTPUT.PUT_LINE('Maintenance mode: OFF');
END IF;
END;
/

-- TASK 1.5: TEST ASSIGNMENT 5 FUNCTIONS
-- Purpose : Verify existing reg_util_pkg functions


DECLARE
v_grade VARCHAR2(1);
v_score NUMBER;

BEGIN

-- Test letter_grade function

v_grade := reg_util_pkg.letter_grade(95);
DBMS_OUTPUT.PUT_LINE('Grade for score 95: ' || v_grade);

-- Test round_score function
v_score := reg_util_pkg.round_score(87.3);
DBMS_OUTPUT.PUT_LINE('Rounded score 87.3: ' || v_score);
END;
/

-- FINAL VERIFICATION

SELECT object_name, object_type, status FROM USER_OBJECTS WHERE object_name = 'TRG_SUPPORT_PKG';
