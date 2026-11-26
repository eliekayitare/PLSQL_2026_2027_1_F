-- ===========================================
-- Assignment 6 - Phase 5: Trigger Management
-- ===========================================

-- List all triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_%'
ORDER BY trigger_name;

-- Disable audit trigger
ALTER TRIGGER trg_enrollments_audit DISABLE;

-- Prove no audit row written
UPDATE enrollments SET score = score WHERE enrollment_id = 1;
SELECT COUNT(*) AS audit_rows_for_1 FROM enrollment_audit WHERE enrollment_id = 1;
ROLLBACK;

-- Re-enable
ALTER TRIGGER trg_enrollments_audit ENABLE;

-- Verify all triggers VALID/ENABLED
SELECT trigger_name, status FROM user_triggers WHERE trigger_name LIKE 'TRG_%';
SELECT object_name, status FROM user_objects
 WHERE object_name IN ('TRG_SUPPORT_PKG','REPORT_PKG') AND object_type='PACKAGE';

-- Re-run baseline queries (same three as Phase 0)




 Query 1: Grade mismatches
PROMPT 'Query 1: Grade mismatches'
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
           WHEN e.score IS NOT NULL THEN 'F'
       END AS correct_grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id
WHERE e.grade IS NOT NULL
  AND e.grade <> CASE
       WHEN e.score >= 90 THEN 'A'
       WHEN e.score >= 80 THEN 'B'
       WHEN e.score >= 70 THEN 'C'
       WHEN e.score >= 60 THEN 'D'
       WHEN e.score IS NOT NULL THEN 'F'
     END;

-- Query 2: Capacity check
PROMPT 'Query 2: Capacity check'
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(e.enrollment_id) AS active_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- Query 3: Formatting check
PROMPT 'Query 3: Formatting check'
SELECT student_id, first_name, last_name, email, status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name);