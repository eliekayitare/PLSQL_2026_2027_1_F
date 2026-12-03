-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 01_setup_and_baseline.sql   (Phase 0)
-- Author  : Munezero Sandra | ID: 28759
-- Run as  : the lecturer user in XEPDB1 (same schema as Assignments 1-5)
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- Pre-flight: things the later scripts rely on
-- (all of these must exist before you continue)
-- ------------------------------------------------------------
PROMPT === Pre-flight check: tables, sequence and Assignment 5 packages ===
SELECT table_name FROM user_tables
 WHERE table_name IN ('STUDENTS','COURSES','ENROLLMENTS','EMPLOYEES','DEPARTMENTS')
 ORDER BY table_name;

SELECT sequence_name FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';

SELECT object_name, object_type, status FROM user_objects
 WHERE object_name IN ('REG_UTIL_PKG','REPORT_PKG','REGISTRAR_PKG')
 ORDER BY object_name, object_type;

-- ------------------------------------------------------------
-- 0.1  The audit table and its sequence
-- ------------------------------------------------------------
-- Re-runnable: drop the objects first if they already exist.
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -942 THEN RAISE; END IF;      -- ORA-00942: table does not exist
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -2289 THEN RAISE; END IF;     -- ORA-02289: sequence does not exist
END;
/

-- The columns copied from ENROLLMENTS are created with CREATE TABLE ... AS SELECT
-- ... WHERE 1 = 0, so they get EXACTLY the same data types as in ENROLLMENTS
-- (no guessing of precision/length). No rows are copied.
CREATE TABLE enrollment_audit AS
SELECT CAST(NULL AS NUMBER)   AS audit_id,
       enrollment_id,
       student_id,
       course_id,
       CAST(NULL AS CHAR(1))  AS action,
       status                 AS old_status,
       status                 AS new_status,
       score                  AS old_score,
       score                  AS new_score,
       grade                  AS old_grade,
       grade                  AS new_grade,
       CAST(NULL AS VARCHAR2(30)) AS changed_by,
       CAST(NULL AS TIMESTAMP)    AS changed_at
  FROM enrollments
 WHERE 1 = 0;

ALTER TABLE enrollment_audit MODIFY (audit_id NOT NULL);
ALTER TABLE enrollment_audit ADD CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id);
ALTER TABLE enrollment_audit ADD CONSTRAINT ck_enrollment_audit_action
      CHECK (action IN ('I','U','D'));
ALTER TABLE enrollment_audit MODIFY (changed_by DEFAULT USER);
ALTER TABLE enrollment_audit MODIFY (changed_at DEFAULT SYSTIMESTAMP);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

PROMPT === Structure of ENROLLMENT_AUDIT ===
SELECT column_name, data_type, data_length, data_precision, data_scale, data_default
  FROM user_tab_columns
 WHERE table_name = 'ENROLLMENT_AUDIT'
 ORDER BY column_id;

-- Informational: the CHECK constraints already on ENROLLMENTS
-- (R8 sets status to 'Dropped'; make sure your table accepts that value)
SELECT constraint_name, search_condition_vc
  FROM user_constraints
 WHERE table_name = 'ENROLLMENTS' AND constraint_type = 'C';

-- ------------------------------------------------------------
-- 0.2  SQL baseline: how clean is the data BEFORE any trigger exists?
--      (keep the output; the same queries run again in 07)
-- ------------------------------------------------------------

PROMPT === Baseline 1: grade mismatches ===
-- The correct grade follows rule R5: score rounded to the nearest 0.5,
-- then 90 A, 80 B, 70 C, 60 D, below 60 F.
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

PROMPT === Baseline 2: courses over capacity  ===
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
  FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
 ORDER BY c.course_code;

PROMPT === Baseline 3: formatting problems in STUDENTS ===
SELECT student_id, first_name, last_name, email
  FROM students
 WHERE email <> LOWER(email)
    OR first_name <> INITCAP(first_name)
    OR last_name  <> INITCAP(last_name)
 ORDER BY student_id;

PROMPT === Baseline row counts (copy these three numbers into the README) ===
SELECT 'Grade mismatches' AS check_name, COUNT(*) AS rows_returned
  FROM (SELECT e.enrollment_id, e.grade,
               CASE
                 WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
                 WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
                 WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
                 WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
                 ELSE 'F'
               END AS correct_grade
          FROM enrollments e
         WHERE e.score IS NOT NULL)
 WHERE grade IS NULL OR grade <> correct_grade
UNION ALL
SELECT 'Courses over capacity', COUNT(*)
  FROM (SELECT c.course_id
          FROM courses c JOIN enrollments e ON e.course_id = c.course_id
         WHERE e.status = 'Active'
         GROUP BY c.course_id, c.max_students
        HAVING COUNT(*) > c.max_students)
UNION ALL
SELECT 'Formatting problems', COUNT(*)
  FROM students
 WHERE email <> LOWER(email)
    OR first_name <> INITCAP(first_name)
    OR last_name  <> INITCAP(last_name);
