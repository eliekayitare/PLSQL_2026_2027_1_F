/* =====================================================================
   File    : 03_test_constraints.sql
   Run as  : LFS_OWNER
   Purpose : Prove the design protects the data. Each block tries to insert
             BAD data and must FAIL with the constraint shown. Nothing is kept
             (each test rolls back). Use this in the demo for "show the rules".
   ===================================================================== */

SET SERVEROUTPUT ON
SET DEFINE OFF

DECLARE
  PROCEDURE try (p_test VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 48) || ' -> bad row was accepted!');
    ROLLBACK;
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 48) || ' -> ' || SUBSTR(SQLERRM, 1, 80));
      ROLLBACK;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Constraint tests (every line should say PASS)');
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 110, '-'));
  try('District in wrong province (29 in province 1)',
      q'[INSERT INTO district VALUES (29, 'Fake', 1)]');
  try('District code out of range (99)',
      q'[INSERT INTO district VALUES (99, 'Fake', 5)]');
  try('Duplicate district name',
      q'[INSERT INTO district VALUES (14, 'Gasabo', 1)]');
  try('Load batch for a survey year not loaded (FK)',
      q'[INSERT INTO load_batch (survey_year, started_by) VALUES (2016, 'admin')]');
  try('Invalid labour status (4)',
      q'[INSERT INTO labour_status VALUES (4, 'Student', 'N')]');
  try('Username not lower case',
      q'[INSERT INTO app_user (username, full_name, email, password_hash, role_code)
         VALUES ('Bob', 'Bob', 'bob@lfs.rw', STANDARD_HASH('x','SHA256'), 'ANALYST')]');
  try('Invalid e-mail',
      q'[INSERT INTO app_user (username, full_name, email, password_hash, role_code)
         VALUES ('bob', 'Bob', 'bob-at-lfs', STANDARD_HASH('x','SHA256'), 'ANALYST')]');
  try('User with unknown role (FK)',
      q'[INSERT INTO app_user (username, full_name, email, password_hash, role_code)
         VALUES ('bob', 'Bob', 'bob@lfs.rw', STANDARD_HASH('x','SHA256'), 'DIRECTOR')]');
  try('Duplicate username',
      q'[INSERT INTO app_user (username, full_name, email, password_hash, role_code)
         VALUES ('admin', 'X', 'x@lfs.rw', STANDARD_HASH('x','SHA256'), 'ADMIN')]');
  try('Parameter outside allowed range (youth max 50)',
      q'[UPDATE system_parameter SET num_value = 50 WHERE param_code = 'YOUTH_MAX_AGE']');
  try('Report reviewed by its own author',
      q'[INSERT INTO report (title, summary, status, created_by, reviewed_by)
         VALUES ('t', 's', 'APPROVED', 1, 1)]');
  try('Report with invalid status',
      q'[INSERT INTO report (title, summary, status, created_by)
         VALUES ('t', 's', 'PUBLISHED', 2)]');
  try('Forecast with unknown method',
      q'[INSERT INTO forecast (indicator_code, group_type, group_value, target_year,
                               method, predicted_value, created_by)
         VALUES ('YOUTH_UR', 'NATIONAL', 'ALL', 2026, 'GUESS', 10, 2)]');
  try('Acknowledged alert without a user',
      q'[INSERT INTO alert (alert_type, severity, message, status)
         VALUES ('TEST', 'INFO', 'x', 'ACKNOWLEDGED')]');
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 110, '-'));
END;
/
