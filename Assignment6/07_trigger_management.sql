SET SERVEROUTPUT ON

-- ===========================================
-- SCRIPT  : 07_trigger_management.sql (Phase 5.2)
-- Purpose : for the database administrator: lists the triggers, shows that
--           a disabled audit trigger writes nothing, checks that everything
--           is VALID and ENABLED, and repeats the Phase 0 baseline
-- Params  : none
-- Returns : none
-- Rules   : R7
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
-- Run this AFTER 06_go_live_test.sql. ALTER TRIGGER is DDL, so it commits
-- implicitly: it must never run in the middle of the Go-Live transaction.

-- -------------------------------------------
-- 1. All the triggers with table, type, event and status
-- -------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- -------------------------------------------
-- 2. Disable the audit trigger and show that no audit row is written
-- -------------------------------------------
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit
WHERE  enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- -------------------------------------------
-- 3. Every trigger and package is VALID, every trigger is ENABLED
-- -------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status AS object_status,
       t.status AS trigger_status
FROM   user_objects o
LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
WHERE  o.object_type = 'TRIGGER'
OR     (o.object_type IN ('PACKAGE', 'PACKAGE BODY')
        AND o.object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG',
                              'REG_CONSTANTS_PKG', 'REGISTRAR_PKG'))
ORDER  BY o.object_type, o.object_name;

-- -------------------------------------------
-- 4. The three Phase 0 baseline queries again
-- -------------------------------------------

-- Query 1: grade mismatches
SELECT e.enrollment_id,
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
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '?') <> CASE
                                WHEN e.score >= 90 THEN 'A'
                                WHEN e.score >= 80 THEN 'B'
                                WHEN e.score >= 70 THEN 'C'
                                WHEN e.score >= 60 THEN 'D'
                                ELSE 'F'
                            END
ORDER  BY e.enrollment_id;

-- Query 2: capacity check
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- Query 3: formatting check
SELECT student_id,
       first_name,
       last_name,
       email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;