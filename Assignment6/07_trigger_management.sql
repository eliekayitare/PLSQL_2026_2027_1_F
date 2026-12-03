-- ============================================================
-- SCRIPT: 07_trigger_management.sql
-- PROJECT: Guarding the Registrar Data - Triggers
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 5 (Task 5.2) - Trigger Administration & Final Baselines
-- ============================================================

SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- 1. List all project triggers from USER_TRIGGERS
-- ------------------------------------------------------------
SELECT 
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM 
    user_triggers
ORDER BY 
    table_name,
    trigger_name;


-- ------------------------------------------------------------
-- 2. Disable trg_enrollments_audit, test DML without auditing,
--    roll back, and re-enable the trigger
-- ------------------------------------------------------------
ALTER TRIGGER trg_enrollments_audit DISABLE;

DECLARE
    v_audit_cnt NUMBER;
BEGIN
    UPDATE enrollments
    SET score = score
    WHERE enrollment_id = 1;

    SELECT COUNT(*)
    INTO v_audit_cnt
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE('Audit rows while trg_enrollments_audit DISABLED: ' || v_audit_cnt || ' (Expected: 0)');
    ROLLBACK;
END;
/

ALTER TRIGGER trg_enrollments_audit ENABLE;


-- ------------------------------------------------------------
-- 3. Verify all triggers are ENABLED and all objects are VALID
-- ------------------------------------------------------------
SELECT 
    trigger_name,
    status AS trigger_status
FROM 
    user_triggers
ORDER BY 
    trigger_name;

SELECT 
    object_name,
    object_type,
    status
FROM 
    user_objects
WHERE 
    object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
ORDER BY 
    object_type,
    object_name;


-- ------------------------------------------------------------
-- 4. Re-run the three Phase 0 SQL Baseline Queries
-- ------------------------------------------------------------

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
FROM 
    enrollments e
JOIN 
    students s ON e.student_id = s.student_id
JOIN 
    courses c ON e.course_id = c.course_id
WHERE 
    e.score IS NOT NULL
  AND NVL(e.grade, 'X') != 
      CASE 
          WHEN e.score >= 90 THEN 'A'
          WHEN e.score >= 80 THEN 'B'
          WHEN e.score >= 70 THEN 'C'
          WHEN e.score >= 60 THEN 'D'
          ELSE 'F'
      END
ORDER BY 
    e.enrollment_id ASC;

-- Baseline Query 2: Capacity Check (Rule R4)
SELECT 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM 
    courses c
JOIN 
    enrollments e ON c.course_id = e.course_id
WHERE 
    e.status = 'Active'
GROUP BY 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
HAVING 
    COUNT(e.enrollment_id) > c.max_students
ORDER BY 
    c.course_code ASC;

-- Baseline Query 3: Formatting Check (Rule R1)
SELECT 
    student_id,
    first_name,
    last_name,
    email
FROM 
    students
WHERE 
    email != LOWER(email)
   OR first_name != INITCAP(first_name)
   OR last_name != INITCAP(last_name)
ORDER BY 
    student_id ASC;