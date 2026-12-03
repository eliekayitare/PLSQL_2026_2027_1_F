-- ==============================================================================
--  FILE    : 07_trigger_management.sql
--  PHASE   : Phase 5.2 - DBA Trigger Management & Post-Test Verification
--  AUTHOR  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================

SET SERVEROUTPUT ON;

-- 1. List all triggers on STUDENTS, COURSES, and ENROLLMENTS
PROMPT === 1. ALL PROJECT TRIGGERS ===
SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM user_triggers
WHERE table_name IN ('STUDENTS', 'COURSES', 'ENROLLMENTS')
ORDER BY table_name, trigger_name;

-- 2. Temporarily disable trg_enrollments_audit, test update, verify 0 audit rows,
--    rollback, and re-enable the trigger
PROMPT === 2. DISABLE / TEST / ROLLBACK / RE-ENABLE AUDIT TRIGGER ===
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
SET score = score
WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_while_disabled
FROM enrollment_audit;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Confirm all triggers are ENABLED/VALID and all packages are VALID
PROMPT === 3. TRIGGER AND PACKAGE STATUS CHECK ===
SELECT trigger_name,
       table_name,
       status
FROM user_triggers
WHERE table_name IN ('STUDENTS', 'COURSES', 'ENROLLMENTS')
ORDER BY table_name, trigger_name;

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_name IN ('TRG_SUPPORT_PKG', 'REG_UTIL_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- 4. Re-run the three Phase 0 baseline queries
PROMPT === 4A. BASELINE 1 RE-CHECK: GRADE MISMATCHES ===
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
           WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
           WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
           WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c  ON e.course_id  = c.course_id
WHERE e.score IS NOT NULL
  AND (
      e.grade IS NULL
      OR e.grade <> CASE
          WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
          WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
          WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
          WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
          ELSE 'F'
      END
  )
ORDER BY e.enrollment_id;

PROMPT === 4B. BASELINE 2 RE-CHECK: CAPACITY CHECK ===
SELECT c.course_id,
       c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

PROMPT === 4C. BASELINE 3 RE-CHECK: FORMATTING CHECK ===
SELECT student_id,
       first_name,
       last_name,
       email,
       status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name))
ORDER BY student_id;