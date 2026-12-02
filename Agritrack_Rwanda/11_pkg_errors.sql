
CREATE OR REPLACE PACKAGE pkg_errors AS

  -- error numbers
  c_not_logged_in   CONSTANT PLS_INTEGER := -20001;
  c_wrong_login     CONSTANT PLS_INTEGER := -20002;
  c_inactive_user   CONSTANT PLS_INTEGER := -20003;
  c_no_permission   CONSTANT PLS_INTEGER := -20004;
  c_wrong_district  CONSTANT PLS_INTEGER := -20005;
  c_record_locked   CONSTANT PLS_INTEGER := -20006;
  c_not_found       CONSTANT PLS_INTEGER := -20007;
  c_invalid_value   CONSTANT PLS_INTEGER := -20008;
  c_duplicate       CONSTANT PLS_INTEGER := -20009;
  c_rule_broken     CONSTANT PLS_INTEGER := -20010;
  c_bad_status      CONSTANT PLS_INTEGER := -20011;

  -- named exceptions, linked to the numbers above
  e_not_logged_in   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_not_logged_in,  -20001);
  e_wrong_login     EXCEPTION;  PRAGMA EXCEPTION_INIT (e_wrong_login,    -20002);
  e_inactive_user   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_inactive_user,  -20003);
  e_no_permission   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_no_permission,  -20004);
  e_wrong_district  EXCEPTION;  PRAGMA EXCEPTION_INIT (e_wrong_district, -20005);
  e_record_locked   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_record_locked,  -20006);
  e_not_found       EXCEPTION;  PRAGMA EXCEPTION_INIT (e_not_found,      -20007);
  e_invalid_value   EXCEPTION;  PRAGMA EXCEPTION_INIT (e_invalid_value,  -20008);
  e_duplicate       EXCEPTION;  PRAGMA EXCEPTION_INIT (e_duplicate,      -20009);
  e_rule_broken     EXCEPTION;  PRAGMA EXCEPTION_INIT (e_rule_broken,    -20010);
  e_bad_status      EXCEPTION;  PRAGMA EXCEPTION_INIT (e_bad_status,     -20011);

  -- the standard message for an error number
  FUNCTION message_for (p_code IN PLS_INTEGER) RETURN VARCHAR2;

  -- raise an error: standard message + the detail of this case
  -- e.g. raise_error(c_no_permission, 'ANALYST cannot add harvests')
  --  -> ORA-20004: Access denied: ANALYST cannot add harvests
  PROCEDURE raise_error (p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);

END pkg_errors;
/

CREATE OR REPLACE PACKAGE BODY pkg_errors AS

  FUNCTION message_for (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN c_not_logged_in  THEN 'You are not logged in. Please log in first'
      WHEN c_wrong_login    THEN 'Wrong username or password'
      WHEN c_inactive_user  THEN 'This account is deactivated. Contact the administrator'
      WHEN c_no_permission  THEN 'Access denied'
      WHEN c_wrong_district THEN 'You can only work on records of your own district'
      WHEN c_record_locked  THEN 'This record is locked (validated) and cannot be changed'
      WHEN c_not_found      THEN 'Record not found'
      WHEN c_invalid_value  THEN 'Invalid value'
      WHEN c_duplicate      THEN 'This record already exists'
      WHEN c_rule_broken    THEN 'Business rule broken'
      WHEN c_bad_status     THEN 'This status change is not allowed'
      ELSE 'Unknown AgriTrack error'
    END;
  END message_for;

  PROCEDURE raise_error (p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    RAISE_APPLICATION_ERROR(
      p_code,
      message_for(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
  END raise_error;

END pkg_errors;
/

SHOW ERRORS PACKAGE BODY pkg_errors

-- ---------------------------------------------------------------------
-- Quick test: raise one error and catch it by its name
-- expected output:  Caught: ORA-20004: Access denied: ANALYST cannot add harvests
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  pkg_errors.raise_error(pkg_errors.c_no_permission, 'ANALYST cannot add harvests');
EXCEPTION
  WHEN pkg_errors.e_no_permission THEN
    DBMS_OUTPUT.PUT_LINE('Caught: ' || SQLERRM);
END;
/






