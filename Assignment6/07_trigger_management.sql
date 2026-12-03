-- ============================================================================
-- Script : 07_trigger_management.sql
-- Purpose: Phase 5.2 - Database administrator trigger inspection, disable/enable
--          test on trg_enrollments_audit, object validity check, and final
--          re-run of the Phase 0 baseline data-quality queries.
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================
SET SERVEROUTPUT ON;

-- 1. List all triggers from USER_TRIGGERS with table, type, triggering event, and status
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
ORDER BY table_name, trigger_name;

-- 2. Disable trg_enrollments_audit, run UPDATE on enrollment_id = 1,
--    verify 0 audit rows written, ROLLBACK, and re-enable the trigger
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
SET score = score
WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_while_disabled
FROM enrollment_audit
WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Verify every trigger and package is VALID and ENABLED
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
ORDER BY table_name, trigger_name;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('TRG_SUPPORT_PKG', 'REG_UTIL_PKG', 'REPORT_PKG', 'REGISTRAR_PKG')
ORDER BY object_name, object_type;

SELECT name, type, line, position, text
FROM user_errors
ORDER BY name, type, line, position;

-- 4. Re-run the three Phase 0 baseline queries
-- Baseline Query 1: Grade mismatches on graded enrollments (Rule R5)
SELECT
    e.enrollment_id,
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
JOIN students s ON e.student_id = s.student_id
JOIN courses c  ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'NULL') <> CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END
ORDER BY e.enrollment_id;

-- Baseline Query 2: Capacity check (Active enrollments > max_students)
SELECT
    c.course_id,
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

-- Baseline Query 3: Student name and email formatting check
SELECT
    student_id,
    first_name,
    last_name,
    email,
    status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name)
ORDER BY student_id;