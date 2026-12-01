-- ============================================================================
-- SCRIPT: 07_trigger_management.sql
-- PHASE : Phase 5.2 - Trigger Management (database administrator script)
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- 1. All the triggers with their table, type, triggering event and status
-- ============================================================================
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;

-- ============================================================================
-- 2. Disable trg_enrollments_audit, change a row, prove that no audit row was
--    written, roll back and enable the trigger again.
--    ALTER TRIGGER is DDL and commits first, so it must not be used in the middle
--    of a test transaction (see README question 2).
-- ============================================================================
ALTER TRIGGER trg_enrollments_audit DISABLE;

VARIABLE b_audit_rows NUMBER
BEGIN
    SELECT COUNT(*) INTO :b_audit_rows FROM enrollment_audit WHERE enrollment_id = 1;
END;
/

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT :b_audit_rows                                                         AS audit_rows_before,
       (SELECT COUNT(*) FROM enrollment_audit WHERE enrollment_id = 1)       AS audit_rows_after
FROM dual;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- ============================================================================
-- 3. Every trigger and the package must be VALID and ENABLED
-- ============================================================================
SELECT t.trigger_name, o.status AS object_status, t.status AS trigger_status
  FROM user_triggers t
  JOIN user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
 ORDER BY t.trigger_name;

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'TRG_SUPPORT_PKG'
 ORDER BY object_type;

-- ============================================================================
-- 4. The three Phase 0 baseline queries again
-- ============================================================================

-- Query 1: Grade mismatches
SELECT
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade                            AS stored_grade,
    CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END                                AS correct_grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE e.score IS NOT NULL
  AND (e.grade IS NULL
       OR e.grade <> CASE
                         WHEN e.score >= 90 THEN 'A'
                         WHEN e.score >= 80 THEN 'B'
                         WHEN e.score >= 70 THEN 'C'
                         WHEN e.score >= 60 THEN 'D'
                         ELSE 'F'
                     END)
ORDER BY e.enrollment_id;

-- Query 2: Capacity check
SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_code;

-- Query 3: Formatting check
SELECT
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE email      <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name  <> INITCAP(last_name)
ORDER BY student_id;