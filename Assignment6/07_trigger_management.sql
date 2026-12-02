-- ===========================================
-- Phase 5: Trigger Management
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET LINESIZE 200;
SET PAGESIZE 100;

PROMPT ========================================
PROMPT Trigger Management Script
PROMPT ========================================
PROMPT

PROMPT 1. List all triggers
PROMPT ========================================

SELECT 
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM USER_TRIGGERS
WHERE trigger_name LIKE 'TRG_%'
ORDER BY table_name, trigger_name;

PROMPT
PROMPT 2. Test trigger disabling/enabling
PROMPT ========================================

PROMPT Disabling trg_enrollments_audit...
ALTER TRIGGER trg_enrollments_audit DISABLE;

PROMPT Testing update with audit disabled...
UPDATE ENROLLMENTS 
SET score = score 
WHERE enrollment_id = 1;

PROMPT Checking for audit row...
DECLARE
    v_audit_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_audit_count
    FROM ENROLLMENT_AUDIT
    WHERE enrollment_id = 1
    AND changed_at >= SYSTIMESTAMP - INTERVAL '1' MINUTE;
    
    IF v_audit_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('✓ PASS: No audit row written (trigger was disabled)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('✗ FAIL: Audit row was written despite trigger being disabled');
    END IF;
END;
/

PROMPT Rolling back test...
ROLLBACK;

PROMPT Enabling trg_enrollments_audit...
ALTER TRIGGER trg_enrollments_audit ENABLE;

PROMPT
PROMPT 3. Verify all triggers and package status
PROMPT ========================================

PROMPT Triggers:
SELECT 
    trigger_name,
    status
FROM USER_TRIGGERS
WHERE trigger_name LIKE 'TRG_%'
ORDER BY trigger_name;

PROMPT
PROMPT Package:
SELECT 
    object_name,
    object_type,
    status
FROM USER_OBJECTS
WHERE object_name = 'TRG_SUPPORT_PKG'
ORDER BY object_type;

PROMPT
PROMPT 4. Re-run baseline queries
PROMPT ========================================

PROMPT Baseline Query 1: Grade Mismatches
PROMPT ========================================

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
AND e.grade != CASE 
    WHEN e.score >= 90 THEN 'A'
    WHEN e.score >= 80 THEN 'B'
    WHEN e.score >= 70 THEN 'C'
    WHEN e.score >= 60 THEN 'D'
    ELSE 'F'
END
ORDER BY e.enrollment_id;

PROMPT If no rows, all grades match scores.
PROMPT

PROMPT Baseline Query 2: Capacity Check
PROMPT ========================================

SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(*) AS active_enrollments
FROM COURSES c
JOIN ENROLLMENTS e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_code, c.course_name, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

PROMPT If no rows, all courses are within capacity.
PROMPT

PROMPT Baseline Query 3: Formatting Check
PROMPT ========================================

SELECT 
    student_id,
    first_name,
    last_name,
    email,
    CASE 
        WHEN email != LOWER(email) THEN 'Email not lowercase'
        WHEN first_name != INITCAP(first_name) THEN 'First name not proper case'
        WHEN last_name != INITCAP(last_name) THEN 'Last name not proper case'
    END AS issue
FROM STUDENTS
WHERE email != LOWER(email)
   OR first_name != INITCAP(first_name)
   OR last_name != INITCAP(last_name)
ORDER BY student_id;

PROMPT If no rows, all student data is properly formatted.
PROMPT

PROMPT ========================================
PROMPT Trigger Management Completed
PROMPT ========================================
PROMPT
PROMPT README Question 2: ALTER TRIGGER and DDL
PROMPT ========================================
PROMPT ALTER TRIGGER is a DDL (Data Definition Language) statement.
PROMPT DDL statements cause an implicit COMMIT of any uncommitted
PROMPT changes in the session. This means if you have pending changes
PROMPT and run ALTER TRIGGER, those changes are automatically committed.
PROMPT
PROMPT That's why trigger management is kept separate from the Go-Live
PROMPT test script - we want to ROLLBACK all test changes at the end,
PROMPT but if we used ALTER TRIGGER during the test, it would commit
PROMPT everything and prevent the rollback.
PROMPT ========================================
