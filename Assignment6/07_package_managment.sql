SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PHASE 5.2 | Trigger management script for the database administrator
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================

-- 1. All triggers with their table, type, event and status
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER  BY table_name, trigger_name;

-- 2. Disable the audit trigger and show that an UPDATE writes no audit row
SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit WHERE enrollment_id = 1;

-- ALTER TRIGGER is DDL: it commits the current transaction (see README question 2)
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after FROM enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Every trigger and the package are VALID and ENABLED
SELECT object_name, object_type, status
FROM   user_objects
WHERE  (object_type = 'TRIGGER' AND object_name LIKE 'TRG\_%' ESCAPE '\')
   OR  object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG')
ORDER  BY object_type, object_name;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER  BY trigger_name;

-- 4. The three Phase 0 baseline queries again
SELECT *
FROM (SELECT e.enrollment_id,
s.first_name || ' ' || s.last_name AS student_name,
c.course_code, e.score, e.grade AS stored_grade,
CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B' WHEN e.score >= 70 THEN 'C'
WHEN e.score >= 60 THEN 'D' ELSE 'F' END AS correct_grade
FROM  enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN  courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL)
WHERE NVL(stored_grade, '?') <> correct_grade
ORDER BY enrollment_id;

SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_enrollments
FROM  courses c
JOIN  enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER  BY c.course_code;

SELECT student_id, first_name, last_name, email,
 INITCAP(first_name) AS correct_first_name,
 INITCAP(last_name)  AS correct_last_name,
 LOWER(email)        AS correct_email
FROM   students
WHERE  email <> LOWER(email) OR first_name <> INITCAP(first_name) OR last_name <> INITCAP(last_name)
ORDER  BY student_id;