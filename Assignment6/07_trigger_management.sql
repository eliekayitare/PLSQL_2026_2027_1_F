-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 07_trigger_management.sql   (Phase 6)
-- Author  : Munezero Sandra | ID: 28759
-- Purpose : list, disable/enable and check the triggers, and repeat the
--           Phase 0 baseline.
-- Why a separate file from 06: ALTER TRIGGER is a DDL statement, and Oracle
-- COMMITS before and after every DDL statement. Inside the Go-Live test that
-- would silently commit the test data and destroy the final ROLLBACK.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
COLUMN trigger_name FORMAT A40
COLUMN table_name FORMAT A40
COLUMN triggering_event FORMAT A40
COLUMN trigger_type FORMAT A40
PROMPT === 1. All triggers in the schema ===
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;



SET NEWPAGE 1
SET FEEDBACK OFF
SET PAGESIZE 50000
PROMPT === 2. Disable the audit trigger, change a row, check, roll back, enable again ===
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT 'audit rows before the UPDATE' AS step, COUNT(*) AS n FROM enrollment_audit;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT 'audit rows after the UPDATE (must be the same)' AS step, COUNT(*) AS n
  FROM enrollment_audit;

ROLLBACK;   -- undo the test update (a plain statement, not DDL)

ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

PROMPT === 3. Everything must be VALID and ENABLED ===
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
   AND object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG',
                       'TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                       'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
                       'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                       'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
 ORDER BY object_type, object_name;

SELECT trigger_name, status FROM user_triggers WHERE status <> 'ENABLED';  -- must return no rows

BEGIN
  DECLARE
    v_invalid  NUMBER;
    v_disabled NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_invalid
      FROM user_objects
     WHERE object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY') AND status <> 'VALID';
    SELECT COUNT(*) INTO v_disabled FROM user_triggers WHERE status <> 'ENABLED';
    DBMS_OUTPUT.PUT_LINE(CASE WHEN v_invalid = 0 AND v_disabled = 0 THEN 'PASS' ELSE 'FAIL' END
      || ' | invalid objects: ' || v_invalid || ', disabled triggers: ' || v_disabled);
  END;
END;
/

PROMPT === 4. Phase 0 baseline queries, run again ===
PROMPT --- Baseline 1: grade mismatches ---
SELECT *
  FROM (SELECT e.enrollment_id,
               s.first_name || ' ' || s.last_name AS student_name,
               c.course_code,
               e.score,
               e.grade AS stored_grade,
               CASE
                 WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
                 WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
                 WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
                 WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
                 ELSE 'F'
               END AS correct_grade
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
          JOIN courses  c ON c.course_id  = e.course_id
         WHERE e.score IS NOT NULL)
 WHERE stored_grade IS NULL OR stored_grade <> correct_grade
 ORDER BY enrollment_id;

PROMPT --- Baseline 2: courses over capacity ---
SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
  FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
 ORDER BY c.course_code;

PROMPT --- Baseline 3: formatting problems in STUDENTS ---
SELECT student_id, first_name, last_name, email
  FROM students
 WHERE email <> LOWER(email)
    OR first_name <> INITCAP(first_name)
    OR last_name  <> INITCAP(last_name)
 ORDER BY student_id;

-- NOTE: the Go-Live test (06) was rolled back, so the old grade mismatches of
-- Baseline 1 are still in the table. To repair the legacy data for good, the
-- Registrar would run the statement below and COMMIT. It is left commented out
-- because it changes real data - uncomment it only if you decide to do that.
-- UPDATE enrollments SET score = score WHERE score IS NOT NULL;
-- COMMIT;
