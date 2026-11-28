-- =====================================================
-- 07_trigger_management.sql  |  Phase 5.2
-- Trigger management script for the DBA
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON

-- ---------- 1. List all my triggers ----------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
                        'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY table_name, trigger_name;

-- ---------- 2. Disable the audit trigger and prove it ----------
ALTER TRIGGER trg_enrollments_audit DISABLE;

-- audit rows before the update
SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

-- audit rows after the update: must be the same (no new row)
SELECT COUNT(*) AS audit_rows_after FROM enrollment_audit;

-- Undo the update FIRST: ALTER TRIGGER is DDL and would commit it
ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- ---------- 3. Everything VALID and ENABLED ----------
SELECT o.object_name, o.object_type, o.status AS valid_status, t.status AS enabled_status
FROM   user_objects o
LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
WHERE  o.object_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                         'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
                         'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                         'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE',
                         'TRG_SUPPORT_PKG')
ORDER  BY o.object_type, o.object_name;

-- ---------- 4. Phase 0 baseline queries again ----------
-- 4a. Grade mismatches
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    ( e.grade IS NULL
         OR e.grade <> CASE
                         WHEN e.score >= 90 THEN 'A'
                         WHEN e.score >= 80 THEN 'B'
                         WHEN e.score >= 70 THEN 'C'
                         WHEN e.score >= 60 THEN 'D'
                         ELSE 'F'
                       END )
ORDER  BY e.enrollment_id;

-- 4b. Capacity check
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 4c. Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER  BY student_id;