-- ==========================================================
-- FILE   : 07_trigger_management.sql
-- Phase  : 5.2 (Trigger management for the database administrator)
-- Author : Nurssah Ufitinema | ID: 29584
-- Run    : after 06_go_live_test.sql, run the whole file in one go
-- ==========================================================
SET SERVEROUTPUT ON;
----1. List all the triggers of this project
SELECT trigger_name, table_name, trigger_type, triggering_event, status FROM user_triggers
WHERE table_name IN ('STUDENTS', 'COURSES', 'ENROLLMENTS') ORDER BY table_name, trigger_name;
----2. Disable the audit trigger and show that no audit row is written
---- ALTER TRIGGER is DDL, it saves everything waiting in the session, so we start clean
ROLLBACK;
ALTER TRIGGER trg_enrollments_audit DISABLE;
SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';
UPDATE enrollments SET score = score WHERE enrollment_id = 1;
---- no audit row for enrollment 1 (expected 0)
SELECT COUNT(*) AS audit_rows_for_enrollment_1 FROM enrollment_audit WHERE enrollment_audit.enrollment_id = 1;
ROLLBACK;
---- enable the trigger again, never leave it disabled
ALTER TRIGGER trg_enrollments_audit ENABLE;
SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';
----3. Every trigger and package must be VALID and ENABLED
SELECT user_triggers.trigger_name, user_triggers.status AS trigger_status, user_objects.status AS object_status
FROM user_triggers JOIN user_objects
    ON user_objects.object_name = user_triggers.trigger_name AND user_objects.object_type = 'TRIGGER'
WHERE user_triggers.table_name IN ('STUDENTS', 'COURSES', 'ENROLLMENTS') ORDER BY user_triggers.trigger_name;
SELECT object_name, object_type, status FROM user_objects
WHERE object_name IN ('TRG_SUPPORT_PKG', 'REG_UTIL_PKG', 'REPORT_PKG') ORDER BY object_name, object_type;
----4. The three Phase 0 baseline queries again
----Query 1: Grade mismatches
SELECT enrollments.enrollment_id, students.first_name || ' ' || students.last_name AS student_name,
    courses.course_code, enrollments.score, enrollments.grade AS stored_grade,
    CASE WHEN enrollments.score >= 90 THEN 'A' WHEN enrollments.score >= 80 THEN 'B'
        WHEN enrollments.score >= 70 THEN 'C' WHEN enrollments.score >= 60 THEN 'D' ELSE 'F' END AS correct_grade
FROM enrollments
    JOIN students ON enrollments.student_id = students.student_id
    JOIN courses ON enrollments.course_id = courses.course_id
WHERE enrollments.score IS NOT NULL
AND (enrollments.grade IS NULL OR enrollments.grade <>
    CASE WHEN enrollments.score >= 90 THEN 'A' WHEN enrollments.score >= 80 THEN 'B'
        WHEN enrollments.score >= 70 THEN 'C' WHEN enrollments.score >= 60 THEN 'D' ELSE 'F' END)
ORDER BY enrollments.enrollment_id;
----Query 2: Capacity check
SELECT courses.course_code, courses.max_students, COUNT(*) AS active_enrollments
FROM courses JOIN enrollments ON enrollments.course_id = courses.course_id
WHERE enrollments.status = 'Active'
GROUP BY courses.course_id, courses.course_code, courses.max_students
HAVING COUNT(*) > courses.max_students ORDER BY courses.course_code;
----Query 3: Formatting check
SELECT students.student_id, students.first_name, students.last_name, students.email FROM students
WHERE students.email <> LOWER(students.email) OR students.first_name <> INITCAP(students.first_name)
OR students.last_name <> INITCAP(students.last_name) ORDER BY students.student_id;