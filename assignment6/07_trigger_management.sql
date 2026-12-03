-- ============================================================
-- Assignment 6 | Phase 5 : Trigger management (script for the DBA)
-- Author   : Uwera Justine || id:28866
-- Run this AFTER the Go-Live test, never inside it (see README question 2).
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
COLUMN trigger_name FORMAT A32
COLUMN table_name FORMAT A14
COLUMN trigger_type FORMAT A24
COLUMN triggering_event FORMAT A36
COLUMN object_name FORMAT A32
 
PROMPT === 1. All my triggers ===
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY table_name, trigger_name;
 
PROMPT === 2. Disable the audit trigger and prove no audit row is written ===
ALTER TRIGGER trg_enrollments_audit DISABLE;       -- DDL: implicit commit happens here
 
UPDATE enrollments SET score = score WHERE enrollment_id = 1;
 
SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit
WHERE  enrollment_id = 1 AND changed_at >= TRUNC(SYSTIMESTAMP);
 
ROLLBACK;                                           -- undo the test update
ALTER TRIGGER trg_enrollments_audit ENABLE;
 
PROMPT === 3. Everything VALID and ENABLED? ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG')
   OR  object_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY object_type, object_name;
 
SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY trigger_name;
 
SELECT COUNT(*) AS compile_errors
FROM   user_errors
WHERE  name LIKE 'TRG\_%' ESCAPE '\' OR name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG');
 
-- ------------------------------------------------------------
--Running these two committed statements lets the triggers repair it,
-- and the baseline queries below then show the improvement.
-- ------------------------------------------------------------
-- UPDATE enrollments SET score = score WHERE score IS NOT NULL;
-- UPDATE students    SET email = email;
-- COMMIT;
 
PROMPT === 4. Baseline 1: grade mismatches ===
SELECT x.enrollment_id, x.student_name, x.course_code, x.score, x.stored_grade, x.correct_grade
FROM (
  SELECT e.enrollment_id,
         s.first_name || ' ' || s.last_name AS student_name,
         c.course_code, e.score, e.grade AS stored_grade,
         CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END AS correct_grade
  FROM   enrollments e
  JOIN   students s ON s.student_id = e.student_id
  JOIN   courses  c ON c.course_id  = e.course_id
  WHERE  e.score IS NOT NULL
) x
WHERE x.stored_grade IS NULL OR x.stored_grade <> x.correct_grade
ORDER BY x.enrollment_id;
 
PROMPT === 4. Baseline 2: courses over capacity ===
SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;
 
PROMPT === 4. Baseline 3: formatting problems ===
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email) OR first_name <> INITCAP(first_name) OR last_name <> INITCAP(last_name)
ORDER BY student_id;
