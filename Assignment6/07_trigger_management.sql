-- =============================================================================
-- SCRIPT  : 07_trigger_management.sql
-- PURPOSE : Phase 5.2 - DBA Trigger Inspection, Disable/Enable Drill & Post-Trigger Baseline
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

-- 1. List all triggers from USER_TRIGGERS
SELECT 
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM USER_TRIGGERS
ORDER BY table_name, trigger_name;

-- 2. Disable trg_enrollments_audit, run update, confirm 0 audit rows, rollback, re-enable
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE ENROLLMENTS SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_while_disabled
FROM ENROLLMENT_AUDIT;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Confirm every trigger and support/report package is VALID and ENABLED
SELECT trigger_name, table_name, status
FROM USER_TRIGGERS
ORDER BY trigger_name;

SELECT object_name, object_type, status
FROM USER_OBJECTS
WHERE object_name IN ('TRG_SUPPORT_PKG', 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- 4. Re-run the three Phase 0 baseline queries to verify post-deployment database state
-- Query 1: Grade Mismatches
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
FROM ENROLLMENTS e
JOIN STUDENTS s ON e.student_id = s.student_id
JOIN COURSES c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'X') <> CASE 
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
      END;

-- Query 2: Capacity Check
SELECT 
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM COURSES c
JOIN ENROLLMENTS e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- Query 3: Formatting Check
SELECT 
    student_id,
    first_name,
    last_name,
    email
FROM STUDENTS
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name));