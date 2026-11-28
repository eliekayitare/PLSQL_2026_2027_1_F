/* NAMES: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 6
   */

-- Phase 5.2: Trigger Management & Post-Setup Verification

SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1 List all triggers in schema
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
ORDER BY table_name, trigger_name;

-- 2 Disable trg_enrollments_audit, run test UPDATE, check no audit row, ROLLBACK, re-enable
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
SET score = score
WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_while_disabled
FROM enrollment_audit
WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

--3 Verify triggers and packages are VALID and ENABLED
SELECT trigger_name, status
FROM user_triggers
ORDER BY trigger_name;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'TRIGGER')
ORDER BY object_type, object_name;

-- 4 Re-run Phase 0 baseline queries
SELECT e.enrollment_id, s.first_name || ' ' || s.last_name AS student_name, c.course_code, e.score, e.grade AS stored_grade,
CASE
WHEN e.score IS NULL THEN NULL
WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
ELSE 'F'
END AS correct_grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c  ON c.course_id  = e.course_id
WHERE e.score IS NOT NULL
AND NVL(e.grade, '##') <> CASE
WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
ELSE 'F'
END
ORDER BY e.enrollment_id;

SELECT c.course_id,c.course_code, c.max_students,
COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_code;

SELECT student_id,first_name, INITCAP(TRIM(first_name)) AS expected_first_name, last_name, INITCAP(TRIM(last_name))  AS expected_last_name, email,
LOWER(TRIM(email)) AS expected_email,
status FROM students WHERE email <> LOWER(email)
OR first_name <> INITCAP(first_name)
OR last_name <> INITCAP(last_name)
ORDER BY student_id;