-- ============================================================================
-- FILE: 07_trigger_management.sql
-- Purpose: DBA trigger inspection, disable/enable test, validity check, and
--          post-change baseline re-verification.
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

SET SERVEROUTPUT ON;

-- 1. List all triggers in schema
SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
  FROM user_triggers
 ORDER BY trigger_name;

-- 2. Disable trg_enrollments_audit, run update, check no audit row, rollback, re-enable
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
   SET score = score
 WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_while_disabled
  FROM enrollment_audit;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Verify all triggers and packages are VALID and ENABLED
SELECT trigger_name,
       table_name,
       trigger_type,
       status
  FROM user_triggers
 ORDER BY trigger_name;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name IN (
           'TRG_SUPPORT_PKG', 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
           'REGISTRAR_PKG', 'REPORT_PKG'
       )
 ORDER BY object_name, object_type;

-- 4. Re-run Phase 0 baseline queries
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score IS NULL THEN NULL
           WHEN ROUND(e.score / 0.5) * 0.5 >= 90 THEN 'A'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 80 THEN 'B'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 70 THEN 'C'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
  FROM enrollments e
  JOIN students s ON e.student_id = s.student_id
  JOIN courses c  ON e.course_id = c.course_id
 WHERE e.score IS NOT NULL
   AND NVL(e.grade, 'X') <> CASE
           WHEN ROUND(e.score / 0.5) * 0.5 >= 90 THEN 'A'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 80 THEN 'B'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 70 THEN 'C'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 60 THEN 'D'
           ELSE 'F'
       END
 ORDER BY e.enrollment_id;

SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
  FROM courses c
  JOIN enrollments e
    ON c.course_id = e.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
 ORDER BY c.course_code;

SELECT s.student_id,
       s.first_name,
       s.last_name,
       s.email
  FROM students s
 WHERE s.email <> LOWER(s.email)
    OR s.first_name <> INITCAP(s.first_name)
    OR s.last_name <> INITCAP(s.last_name)
 ORDER BY s.student_id;