-- =====================================================================
-- ARMS - the four audit triggers in action
-- Run after 10_verify_load.sql (and demo1_business_rules.sql, if you run it).
--
-- Users: 1 = admin.eric, 2 = registrar.ange, 3 = grace.mukamana,
--        5 = linda.uwera, 6 = alice.johnson
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 220
COLUMN app_username FORMAT A16
COLUMN table_name   FORMAT A12
COLUMN action       FORMAT A11
COLUMN record_key   FORMAT A48
COLUMN old_values   FORMAT A30
COLUMN new_values   FORMAT A40
COLUMN program      FORMAT A20

-- The bulk load wrote ONE summary row, not one per loaded record
SELECT audit_id, action, new_values, app_username
FROM   Audit_Log
WHERE  action LIKE 'BULK%';

-- Remember where the history is now, to show only this demo's rows
VARIABLE start_id NUMBER
EXEC SELECT NVL(MAX(audit_id), 0) INTO :start_id FROM Audit_Log;

-- ---------------- Changes made through the app ----------------------
-- Trigger 3 (ENROLLMENTS): the registrar enrolls Alice
EXEC pkg_academic.enroll(2, 1, 4, 'Spring 2027');

-- Trigger 1 (GRADES): instructor Grace enters a grade
EXEC pkg_academic.submit_grade(3, 4, 1, 'Fall 2026', 'B', 'Audit demo');

-- Trigger 4 (APP_USERS): the admin deactivates, then re-activates Linda
EXEC pkg_security.set_status(1, 5, 'INACTIVE');
EXEC pkg_security.set_status(1, 5, 'ACTIVE');

-- ---------------- A change made straight in SQL ---------------------
-- Trigger 2 (STUDENTS): nobody logged in to the app, so the history
-- shows (direct SQL) with the database user and the program used
EXEC pkg_security.log_out;
UPDATE Students SET contact_info = 'alice.johnson@newmail.com' WHERE student_id = 1;
COMMIT;

-- ---------------- A change that is rolled back ----------------------
-- Its audit row is rolled back with it: the history shows only real changes
UPDATE Grades SET grade = 'F' WHERE student_id = 1 AND course_id = 1;
ROLLBACK;

-- ---------------- What the triggers recorded ------------------------
SELECT audit_id, table_name, action, record_key, old_values, new_values,
       app_username, db_user, program
FROM   Audit_Log
WHERE  audit_id > :start_id
ORDER  BY audit_id;

-- The registrar reads the history; a student cannot (ORA-20002)
EXEC pkg_audit.show_history(2, 'APP_USERS', 2);
EXEC pkg_audit.show_history(6);

-- Nobody can rewrite the history                         -> ORA-20501
DELETE FROM Audit_Log WHERE audit_id = 1;
UPDATE Audit_Log SET app_username = 'someone.else' WHERE audit_id = 1;

-- Who changed what, per app user
SELECT app_username, table_name, action, COUNT(*) AS changes
FROM   Audit_Log
GROUP  BY app_username, table_name, action
ORDER  BY app_username, table_name, action;

EXEC pkg_security.log_out;
