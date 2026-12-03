-- ===========================================
-- SCRIPT : 07_trigger_management.sql (Phase 5.2, for the DBA)
-- Run AFTER the Go-Live test. ALTER TRIGGER is DDL = implicit COMMIT.
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN trigger_name FORMAT A32
COLUMN table_name   FORMAT A14
COLUMN trigger_type FORMAT A18
COLUMN triggering_event FORMAT A34
COLUMN object_name  FORMAT A32

-- 1. All triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

 2. Disable the audit trigger, change data, prove nothing was audited
COLUMN ma NEW_VALUE v_audit_before NOPRINT
SELECT COUNT(*) AS ma FROM enrollment_audit WHERE enrollment_id = 1;

ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_now, &v_audit_before AS audit_rows_before
FROM  enrollment_audit WHERE enrollment_id = 1;    

ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Everything VALID and ENABLED
SELECT t.trigger_name, t.status AS enabled_status, o.status AS valid_status
FROM  user_triggers t
JOIN user_objects o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
ORDER  BY t.trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG'
ORDER  BY object_type;

-- 4. Phase 0 baseline queries again
SELECT *
FROM  (SELECT e.enrollment_id, s.first_name || ' ' || s.last_name AS student_name,
c.course_code, e.score, e.grade AS stored_grade,
CASE 
WHEN e.score >= 90 THEN 'A' 
WHEN e.score >= 80 THEN 'B'
WHEN e.score >= 70 THEN 'C' 
WHEN e.score >= 60 THEN 'D'
ELSE 'F' 
END AS correct_grade
FROM   enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL)
WHERE  NVL(stored_grade, '~') <> correct_grade
ORDER  BY enrollment_id;

SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
OR first_name <> INITCAP(first_name)
OR  last_name  <> INITCAP(last_name);
