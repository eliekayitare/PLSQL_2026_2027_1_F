-- ============================================================
-- File   : 07_trigger_management.sql
-- Phase  : 5 - Trigger management (for the DBA)
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Needs  : 01 - 06 executed successfully
-- Note   : ALTER TRIGGER is DDL, so it COMMITS the session first.
--          That is why this script is separate from the Go-Live test,
--          which must stay in one transaction ending with ROLLBACK.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 250
SET PAGESIZE 100
COLUMN trigger_name     FORMAT A30
COLUMN table_name       FORMAT A14
COLUMN trigger_type     FORMAT A20
COLUMN triggering_event FORMAT A30
COLUMN object_name      FORMAT A30

-- ------------------------------------------------------------
-- 1. List all triggers: table, type, event and status
-- ------------------------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- ------------------------------------------------------------
-- 2. Disable trg_enrollments_audit and show that nothing is logged
-- ------------------------------------------------------------

-- 2.1 Disable (DDL: implicit commit before and after)
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- 2.2 Audit rows before the update
SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit;

-- 2.3 The update (enrollment 1 is changed, but the trigger is off)
UPDATE enrollments SET score = score WHERE enrollment_id = 1;

-- 2.4 Audit rows after the update: must be the same number
SELECT COUNT(*) AS audit_rows_after FROM enrollment_audit;

SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit
WHERE  enrollment_id = 1
AND    changed_at >= SYSTIMESTAMP - INTERVAL '5' MINUTE;

-- 2.5 Undo the update, then enable the trigger again
ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- 2.6 Proof that the trigger works again: the same update is now logged
SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after FROM enrollment_audit;

ROLLBACK;   -- nothing is kept

-- ------------------------------------------------------------
-- 3. Everything must be VALID and ENABLED
-- ------------------------------------------------------------

-- 3.1 Every trigger: enabled in USER_TRIGGERS, valid in USER_OBJECTS
SELECT t.trigger_name,
       t.status  AS trigger_status,
       o.status  AS object_status
FROM   user_triggers t
       JOIN user_objects o
         ON  o.object_name = t.trigger_name
         AND o.object_type = 'TRIGGER'
ORDER  BY t.trigger_name;

-- 3.2 Summary: both numbers must be 0
SELECT COUNT(CASE WHEN t.status <> 'ENABLED' THEN 1 END) AS triggers_not_enabled,
       COUNT(CASE WHEN o.status <> 'VALID'   THEN 1 END) AS triggers_not_valid
FROM   user_triggers t
       JOIN user_objects o
         ON  o.object_name = t.trigger_name
         AND o.object_type = 'TRIGGER';

-- 3.3 Every package (specification and body)
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER  BY object_name, object_type;

-- 3.4 Any invalid object left in the schema? (expected: no rows)
SELECT object_name, object_type, status
FROM   user_objects
WHERE  status <> 'VALID';

-- ------------------------------------------------------------
-- 4. Phase 0 baseline queries again
-- ------------------------------------------------------------

-- Query 1: Grade mismatches (stored grade <> grade given by rule R5)
SELECT *
FROM  (SELECT e.enrollment_id,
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
       FROM   enrollments e
       JOIN   students s ON s.student_id = e.student_id
       JOIN   courses  c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL)
WHERE  stored_grade IS NULL
   OR  stored_grade <> correct_grade
ORDER  BY enrollment_id;

-- Query 2: Capacity check (Active enrollments > max_students)
SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- Query 3: Formatting check (e-mail not lower case / names not INITCAP)
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER  BY student_id;



