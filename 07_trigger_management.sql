-- ===================================
-- SCRIPT  : 07_trigger_management.sql
-- Purpose : Phase 5.2 - Trigger Management for DBA
-- Author  : Uwase Quesie | ID: 29208
-- ===================================
SET SERVEROUTPUT ON;
SELECT trigger_name, table_name, trigger_type, triggering_event, status FROM user_triggers WHERE trigger_name LIKE 'TRG_%';
ALTER TRIGGER trg_enrollments_audit DISABLE;
UPDATE enrollments SET score = score WHERE enrollment_id = 1;
SELECT COUNT(*) AS audit_rows FROM enrollment_audit WHERE enrollment_id = 1 AND changed_at >= SYSTIMESTAMP - INTERVAL '5' MINUTE;
ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'TRG_SUPPORT_PKG';
SELECT trigger_name, status FROM user_triggers WHERE trigger_name LIKE 'TRG_%';

PROMPT --- Query 1: Grade Mismatches ---
SELECT e.enrollment_id, s.first_name || ' ' || s.last_name AS student_name, c.course_code, e.score, e.grade AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B' WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END AS correct_grade
FROM enrollments e JOIN students s ON s.student_id = e.student_id JOIN courses c ON c.course_id = e.course_id
WHERE e.score IS NOT NULL AND e.grade != CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B' WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END;

PROMPT --- Query 2: Capacity Check ---
SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_enrollments
FROM courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active' GROUP BY c.course_code, c.max_students HAVING COUNT(e.enrollment_id) > c.max_students;

PROMPT --- Query 3: Formatting Check ---
SELECT student_id, first_name, last_name, email FROM students
WHERE first_name != INITCAP(first_name) OR last_name != INITCAP(last_name) OR email != LOWER(email);