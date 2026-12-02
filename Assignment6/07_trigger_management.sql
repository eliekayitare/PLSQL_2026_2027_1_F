-- ===========================================
-- Assignment 6 - Phase 5: Trigger Management (for the DBA)
-- Author : NIYOYITA Larissa Daniella | ID: 29556
-- Run AFTER 06_go_live_test.sql. ALTER TRIGGER is DDL and commits
-- implicitly, so this is kept out of the Go-Live transaction.
-- ===========================================
SET SERVEROUTPUT ON
SET AUTOCOMMIT OFF

-- Safety: nothing may be pending, because the first ALTER TRIGGER would commit it
ROLLBACK;

-- 1. All my triggers: table, type, event, status and compile validity
PROMPT === 1. Triggers ===
SELECT t.trigger_name, t.table_name, t.trigger_type,
       t.triggering_event, t.status, o.status AS validity
  FROM user_triggers t
  JOIN user_objects  o ON o.object_name = t.trigger_name
                      AND o.object_type = 'TRIGGER'
 WHERE t.trigger_name LIKE 'TRG\_%' ESCAPE '\'
 ORDER BY t.trigger_name;

-- 2. Disable the audit trigger and prove no audit row is written
PROMPT === 2. Audit trigger disabled ===
VARIABLE v_before NUMBER

ALTER TRIGGER trg_enrollments_audit DISABLE;

BEGIN
    SELECT COUNT(*) INTO :v_before FROM enrollment_audit;
END;
/

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT :v_before AS audit_rows_before,
       COUNT(*)  AS audit_rows_after,
       CASE WHEN COUNT(*) = :v_before
            THEN 'PASS: no audit row written'
            ELSE 'FAIL: audit row written' END AS result
  FROM enrollment_audit;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Every trigger and the package are VALID and ENABLED
PROMPT === 3. Final status ===
SELECT t.trigger_name, t.status AS trigger_status, o.status AS validity
  FROM user_triggers t
  JOIN user_objects  o ON o.object_name = t.trigger_name
                      AND o.object_type = 'TRIGGER'
 WHERE t.trigger_name LIKE 'TRG\_%' ESCAPE '\'
 ORDER BY t.trigger_name;

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG')
   AND object_type IN ('PACKAGE', 'PACKAGE BODY')
 ORDER BY object_name, object_type;

-- 4. Phase 0 baseline queries again (same text as 01_setup_and_baseline.sql)
PROMPT === Query 1: Grade mismatches ===
SELECT enrollment_id, student_name, course_code,
       score, stored_grade, correct_grade
  FROM (SELECT e.enrollment_id,
               s.first_name || ' ' || s.last_name AS student_name,
               c.course_code,
               e.score,
               e.grade AS stored_grade,
               CASE
                   WHEN e.score >= 90 THEN 'A'
                   WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C'
                   WHEN e.score >= 60 THEN 'D'
                   WHEN e.score IS NOT NULL THEN 'F'
               END AS correct_grade
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
          JOIN courses  c ON c.course_id  = e.course_id
         WHERE e.score IS NOT NULL OR e.grade IS NOT NULL)
 WHERE LNNVL(stored_grade = correct_grade)
 ORDER BY enrollment_id;

PROMPT === Query 2: Capacity check ===
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(e.enrollment_id) AS active_count
  FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

PROMPT === Query 3: Formatting check ===
SELECT student_id, first_name, last_name, email, status
  FROM students
 WHERE email      <> LOWER(email)
    OR first_name <> INITCAP(first_name)
    OR last_name  <> INITCAP(last_name);