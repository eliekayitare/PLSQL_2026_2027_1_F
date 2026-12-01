-- ===========================================
-- FILE: 07_trigger_management.sql (Phase 5.2)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- Run AFTER the Go-Live test. ALTER TRIGGER is DDL, so it lives in this
-- separate script and not inside the Go-Live transaction.
-- ===========================================
SET SERVEROUTPUT ON

-- 1. All my triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER  BY table_name, trigger_name;

-- 2. Disable the audit trigger and show that no audit row is written
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Everything VALID and ENABLED
SELECT object_name, object_type, status
FROM   user_objects
WHERE  (object_type = 'TRIGGER' AND object_name LIKE 'TRG\_%' ESCAPE '\')
OR     (object_type IN ('PACKAGE', 'PACKAGE BODY')
        AND object_name IN ('TRG_SUPPORT_PKG', 'REG_UTIL_PKG', 'REPORT_PKG'))
ORDER  BY object_type, object_name;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER  BY trigger_name;

-- 4. Phase 0 baseline queries again
SELECT e.enrollment_id, s.first_name || ' ' || s.last_name AS student_name,
       c.course_code, e.score, e.grade AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '~') <> CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F' END
ORDER  BY e.enrollment_id;

SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email) OR first_name <> INITCAP(first_name)
OR     last_name <> INITCAP(last_name)
ORDER  BY student_id;