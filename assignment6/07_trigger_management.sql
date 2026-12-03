-- ===========================================
-- FILE    : 07_trigger_management.sql   (Phase 5.2)
-- Purpose : DBA script - list the triggers, disable/enable the audit
--           trigger safely, check everything is VALID and ENABLED,
--           and run the Phase 0 baseline queries again
-- Run as  : lecturer, F5 (after 06)
-- Note    : ALTER TRIGGER is DDL and commits the session's open work,
--           which is why this script is kept apart from 06.
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- -------------------------------------------
-- 1. All my triggers
-- -------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- -------------------------------------------
-- 2. Disable the audit trigger, change a row, prove nothing is audited
-- -------------------------------------------
VARIABLE v_last_audit NUMBER
BEGIN
  SELECT NVL(MAX(audit_id), 0) INTO :v_last_audit FROM enrollment_audit;
END;
/

ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS new_audit_rows          -- 0: the disabled trigger wrote nothing
FROM   enrollment_audit
WHERE  audit_id > :v_last_audit;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- -------------------------------------------
-- 3. Every trigger and the package: VALID and ENABLED
-- -------------------------------------------
SELECT o.object_name, o.object_type, o.status AS compile_status, t.status AS trigger_status
FROM   user_objects o
LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
WHERE  o.object_type = 'TRIGGER'
OR     o.object_name = 'TRG_SUPPORT_PKG'
ORDER  BY o.object_type, o.object_name;

-- -------------------------------------------
-- 4. The three Phase 0 baseline queries again
-- -------------------------------------------
-- 4a Grade mismatches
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
AND    NVL(e.grade, '-') <> CASE
                              WHEN e.score >= 90 THEN 'A'
                              WHEN e.score >= 80 THEN 'B'
                              WHEN e.score >= 70 THEN 'C'
                              WHEN e.score >= 60 THEN 'D'
                              ELSE 'F'
                            END
ORDER  BY e.enrollment_id;

-- 4b Capacity check
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- 4c Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;
