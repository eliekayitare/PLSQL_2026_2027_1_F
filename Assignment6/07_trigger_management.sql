-- ============================================================================
-- SCRIPT: 07_trigger_management.sql
-- PHASE : Phase 5.2 - Trigger management (for the database administrator)
-- Run this after 06_go_live_test.sql. ALTER TRIGGER is DDL (it commits),
-- so it is kept out of the Go-Live test.
-- Author: Hirwa Elysee | ID: 29058
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- 1. All my triggers with their table, type, event and status
-- ============================================================================
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 WHERE trigger_name LIKE 'TRG\_%' ESCAPE '\'
 ORDER BY table_name, trigger_name;

-- ============================================================================
-- 2. Disable the audit trigger, prove nothing is audited, enable it again
-- ============================================================================
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit WHERE enrollment_id = 1;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after FROM enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- ============================================================================
-- 3. Every trigger and the package are VALID and ENABLED
-- ============================================================================
SELECT o.object_name,
       o.object_type,
       o.status            AS valid_status,
       NVL(t.status, '-')  AS enabled_status
  FROM user_objects o
  LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
 WHERE o.object_name LIKE 'TRG\_%' ESCAPE '\'
 ORDER BY o.object_type, o.object_name;

-- ============================================================================
-- 4. The three Phase 0 baseline queries again
-- ============================================================================

-- Query 1: Grade mismatches
SELECT *
  FROM (SELECT e.enrollment_id,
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
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
          JOIN courses  c ON c.course_id  = e.course_id
         WHERE e.score IS NOT NULL)
 WHERE stored_grade IS NULL
    OR stored_grade <> correct_grade
 ORDER BY enrollment_id;

-- Query 2: Capacity check
SELECT c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
  FROM courses c
  JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
 GROUP BY c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
 ORDER BY c.course_code;

-- Query 3: Formatting check
SELECT student_id, first_name, last_name, email
  FROM students
 WHERE email <> LOWER(email)
    OR first_name <> INITCAP(first_name)
    OR last_name  <> INITCAP(last_name)
 ORDER BY student_id;
