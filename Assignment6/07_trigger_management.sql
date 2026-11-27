-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 07_trigger_management.sql
-- Phase   : 5 - Trigger management (for the database administrator)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- Note    : run this script AFTER the Go-Live test. ALTER TRIGGER is
--           DDL, which commits the session's work (README question 2),
--           so it is kept out of the Go-Live test script.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- 1. All triggers: table, type, triggering event and status
-- ------------------------------------------------------------
SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- ------------------------------------------------------------
-- 2. Disable trg_enrollments_audit, change a row, show that no audit
--    row was written, roll back, and enable the trigger again
-- ------------------------------------------------------------
ALTER TRIGGER trg_enrollments_audit DISABLE;

DECLARE
    v_start TIMESTAMP := SYSTIMESTAMP;
    v_count NUMBER;
BEGIN
    UPDATE enrollments
    SET    score = score
    WHERE  enrollment_id = 1;

    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollment_audit
    WHERE  enrollment_id = 1
    AND    changed_at   >= v_start;

    DBMS_OUTPUT.PUT_LINE('Audit rows written for enrollment 1 while the trigger was disabled: '
                         || v_count);
    ROLLBACK;
END;
/

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- ------------------------------------------------------------
-- 3. Every trigger and the package: VALID and ENABLED
-- ------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status AS object_status,
       t.status AS trigger_status
FROM   user_objects o
       LEFT JOIN user_triggers t
              ON t.trigger_name = o.object_name
WHERE  o.object_type = 'TRIGGER'
OR     o.object_name = 'TRG_SUPPORT_PKG'
ORDER  BY o.object_type, o.object_name;

-- ------------------------------------------------------------
-- 4. The three Phase 0 baseline queries again
-- ------------------------------------------------------------

-- Query 1: Grade mismatches
SELECT enrollment_id,
       student_name,
       course_code,
       score,
       stored_grade,
       correct_grade
FROM  (SELECT e.enrollment_id,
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
       FROM   enrollments e
              JOIN students s ON s.student_id = e.student_id
              JOIN courses  c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL)
WHERE  stored_grade IS NULL
OR     stored_grade <> correct_grade
ORDER  BY enrollment_id;

-- Query 2: Capacity check
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
       JOIN enrollments e
         ON e.course_id = c.course_id
        AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- Query 3: Formatting check
SELECT student_id,
       first_name,
       last_name,
       email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;
