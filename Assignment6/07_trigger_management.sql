-- ===========================================
-- SCRIPT  : 07_trigger_management.sql
-- Purpose : DBA script - list, disable/enable, verify triggers
-- Warning : ALTER TRIGGER is DDL (implicit COMMIT). Run with
--           nothing uncommitted in the session.
-- Author  : Melissa Fred | ID: 20251SEN184
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1. All triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- 2. Disable the audit trigger and prove no audit row is written
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after  FROM enrollment_audit;   -- same number as before

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Every trigger and package VALID and ENABLED
SELECT object_name, object_type, status
FROM   user_objects
WHERE  (object_type = 'TRIGGER')
   OR  (object_type IN ('PACKAGE', 'PACKAGE BODY')
        AND object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG'))
ORDER  BY object_type, object_name;

SELECT trigger_name, status
FROM   user_triggers
WHERE  status <> 'ENABLED';            -- must return no rows

-- 4. Phase 0 baseline queries again
-- 4a. Grade mismatches
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student,
       c.course_code, e.score, e.grade AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END AS correct_grade
FROM   enrollments e
       JOIN students s ON s.student_id = e.student_id
       JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '?') <> CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F' END;

-- 4b. Capacity check
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 4c. Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name);