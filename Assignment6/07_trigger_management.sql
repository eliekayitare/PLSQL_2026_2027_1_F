-- ============================================================================
-- SCRIPT  : 07_trigger_management.sql
-- PURPOSE : Phase 5.2 - DBA Trigger Inspection, Disable/Enable Demonstration,
--           Object Status Verification, and Post-Project Baseline Re-Run
-- MODULE  : Registrar Module 2.0 - Triggers
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

SET SERVEROUTPUT ON;

-- ----------------------------------------------------------------------------
-- 1. List All Module Triggers from USER_TRIGGERS
-- ----------------------------------------------------------------------------
SELECT 
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_%'
ORDER BY table_name, trigger_type, trigger_name;

-- ----------------------------------------------------------------------------
-- 2. Disable trg_enrollments_audit, Update Enrollment 1, Verify 0 Audit Rows,
--    Rollback, and Re-Enable trg_enrollments_audit
-- ----------------------------------------------------------------------------
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
SET score = score
WHERE enrollment_id = 1;

-- Confirm no audit row was written while trigger is disabled
SELECT COUNT(*) AS audit_rows_while_disabled
FROM enrollment_audit;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- ----------------------------------------------------------------------------
-- 3. Confirm Every Trigger and Package Is VALID and ENABLED
-- ----------------------------------------------------------------------------
SELECT 
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
  AND (object_name LIKE 'TRG_%'
       OR object_name IN ('TRG_SUPPORT_PKG', 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG'))
ORDER BY object_type, object_name;

SELECT 
    trigger_name,
    status AS trigger_status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_%'
ORDER BY trigger_name;

-- ----------------------------------------------------------------------------
-- 4. Re-Run the Three Phase 0 Baseline Queries
-- ----------------------------------------------------------------------------

-- Baseline Query 1: Grade Mismatches (Rule R5)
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
JOIN courses c  ON e.course_id  = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'NONE') <> CASE 
                                  WHEN e.score >= 90 THEN 'A'
                                  WHEN e.score >= 80 THEN 'B'
                                  WHEN e.score >= 70 THEN 'C'
                                  WHEN e.score >= 60 THEN 'D'
                                  ELSE 'F'
                              END
ORDER BY e.enrollment_id;

-- Baseline Query 2: Capacity Check (Rule R4)
SELECT 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e 
    ON c.course_id = e.course_id
   AND e.status = 'Active'
GROUP BY 
    c.course_id, 
    c.course_code, 
    c.course_name, 
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

-- Baseline Query 3: Formatting Check (Rule R1)
SELECT 
    student_id,
    first_name,
    last_name,
    email,
    status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name  <> INITCAP(TRIM(last_name))
ORDER BY student_id;