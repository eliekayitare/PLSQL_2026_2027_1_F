-- ===========================================
-- SCRIPT  : 07_trigger_management.sql
-- Phase   : 5 - Trigger management
-- Purpose : lists the eight triggers, proves a disabled trigger stops
--           auditing, proves re-enabling restores it, then re-runs the
--           Phase 0 baseline with everything ENABLED and VALID
-- Objects : none created or dropped; reads USER_TRIGGERS, USER_OBJECTS
-- Rules   : R1-R11 (verification)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- ALTER TRIGGER is DDL. Oracle commits the session's pending work
-- before and after the statement, and the ALTER itself cannot be
-- rolled back. Run this script when the session has nothing
-- uncommitted (06 ends with ROLLBACK) and never inside 06.
--
-- The disable experiment is deliberately ordered:
--   DISABLE  (commits) -> UPDATE -> prove no audit row -> ROLLBACK
--   -> prove the row is back -> ENABLE (commits)
-- The ROLLBACK must run before ENABLE, otherwise ENABLE would commit
-- the test update.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN trigger_name    FORMAT A32 HEADING 'TRIGGER'
COLUMN table_name      FORMAT A12 HEADING 'TABLE'
COLUMN trigger_type    FORMAT A18 HEADING 'TYPE'
COLUMN triggering_event FORMAT A42 HEADING 'EVENT'
COLUMN status          FORMAT A10 HEADING 'STATUS'
COLUMN object_name     FORMAT A30 HEADING 'OBJECT'
COLUMN object_type     FORMAT A14 HEADING 'TYPE'
COLUMN audit_id        FORMAT 99999 HEADING 'AUDIT'
COLUMN action          FORMAT A3 HEADING 'ACT'
COLUMN old_score       FORMAT 999.9 HEADING 'OLD'
COLUMN new_score       FORMAT 999.9 HEADING 'NEW'
COLUMN old_grade       FORMAT A4 HEADING 'OLD'
COLUMN new_grade       FORMAT A4 HEADING 'NEW'


PROMPT
PROMPT ===========================================================
PROMPT 1. Every trigger this module created
PROMPT ===========================================================
PROMPT BEFORE EACH ROW  = row level, fires once per changed row
PROMPT AFTER  EACH ROW  = row level, sees the row already changed
PROMPT BEFORE STATEMENT = once per statement, before any row
PROMPT AFTER  STATEMENT = once per statement, after every row
PROMPT

SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE',
                        'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE',
                        'TRG_COURSES_PROTECT',
                        'TRG_ENROLLMENTS_AUDIT',
                        'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY',
                        'TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY trigger_name;

-- Must be 8.
SELECT COUNT(*) AS trigger_count
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE',
                        'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE',
                        'TRG_COURSES_PROTECT',
                        'TRG_ENROLLMENTS_AUDIT',
                        'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY',
                        'TRG_ENROLLMENTS_MAINTENANCE');

-- Must be 0 before the experiment starts.
SELECT COUNT(*) AS not_enabled_before
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE',
                        'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE',
                        'TRG_COURSES_PROTECT',
                        'TRG_ENROLLMENTS_AUDIT',
                        'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY',
                        'TRG_ENROLLMENTS_MAINTENANCE')
AND    status <> 'ENABLED';


PROMPT
PROMPT ===========================================================
PROMPT 2. Disable the audit trigger, change a row, prove no audit
PROMPT ===========================================================
PROMPT If this count is 0, enrollment 1 does not exist in your
PROMPT database: pick another enrolment_id and say so in I3.
PROMPT

SELECT COUNT(*) AS enrollment_1_rows
FROM   enrollments
WHERE  enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_for_enrollment_1_before
FROM   enrollment_audit
WHERE  enrollment_id = 1;

-- DDL: commits anything pending in this session.
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- Ordinary DML; the audit trigger is off, so nothing should be logged.
UPDATE enrollments
SET    score = 88
WHERE  enrollment_id = 1;

-- The change itself is visible: score 88, grade B (R5 re-derived it).
SELECT enrollment_id, score, grade, status
FROM   enrollments
WHERE  enrollment_id = 1;

-- Still the same number as before: the disabled trigger wrote nothing.
SELECT COUNT(*) AS audit_rows_after_disabled_update
FROM   enrollment_audit
WHERE  enrollment_id = 1;

ROLLBACK;

-- Back to the original value: the ROLLBACK undid the test update.
SELECT enrollment_id, score, grade, status
FROM   enrollments
WHERE  enrollment_id = 1;

-- DDL again; the transaction is already clean.
ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';


PROMPT
PROMPT ===========================================================
PROMPT 3. Prove the re-enabled trigger audits again
PROMPT ===========================================================
PROMPT The smallest safe test: one UPDATE, check one audit row,
PROMPT ROLLBACK. The UPDATE and its audit row disappear together.
PROMPT

UPDATE enrollments
SET    score = 89
WHERE  enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after_enabled_update
FROM   enrollment_audit
WHERE  enrollment_id = 1;

SELECT audit_id, action, old_score, new_score, old_grade, new_grade
FROM   enrollment_audit
WHERE  enrollment_id = 1
ORDER  BY audit_id;

ROLLBACK;

SELECT COUNT(*) AS audit_rows_after_proof_rollback
FROM   enrollment_audit
WHERE  enrollment_id = 1;

-- Data is back at the original score.
SELECT enrollment_id, score, grade, status
FROM   enrollments
WHERE  enrollment_id = 1;


PROMPT
PROMPT ===========================================================
PROMPT 4. Final state: every trigger ENABLED, every object VALID
PROMPT ===========================================================

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE',
                        'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE',
                        'TRG_COURSES_PROTECT',
                        'TRG_ENROLLMENTS_AUDIT',
                        'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY',
                        'TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG',
                       'REPORT_PKG',
                       'REG_CONSTANTS_PKG',
                       'REG_UTIL_PKG',
                       'REGISTRAR_PKG',
                       'ENROLLMENT_AUDIT',
                       'ENROLLMENT_AUDIT_SEQ')
ORDER  BY object_name, object_type;

-- Must be 0: nothing of ours is INVALID.
SELECT COUNT(*) AS invalid_objects
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG',
                       'REPORT_PKG',
                       'REG_CONSTANTS_PKG',
                       'REG_UTIL_PKG',
                       'REGISTRAR_PKG',
                       'ENROLLMENT_AUDIT',
                       'ENROLLMENT_AUDIT_SEQ',
                       'TRG_STUDENTS_VALIDATE',
                       'TRG_ENROLLMENTS_BEFORE_INSERT',
                       'TRG_ENROLLMENTS_SCORE',
                       'TRG_COURSES_PROTECT',
                       'TRG_ENROLLMENTS_AUDIT',
                       'TRG_STUDENTS_STATUS_CASCADE',
                       'TRG_ENROLLMENTS_CAPACITY',
                       'TRG_ENROLLMENTS_MAINTENANCE')
AND    status <> 'VALID';

-- Must be 8.
SELECT COUNT(*) AS enabled_triggers
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE',
                        'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE',
                        'TRG_COURSES_PROTECT',
                        'TRG_ENROLLMENTS_AUDIT',
                        'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY',
                        'TRG_ENROLLMENTS_MAINTENANCE')
AND    status = 'ENABLED';


PROMPT
PROMPT ===========================================================
PROMPT 5. Phase 0 baseline re-run (compare with 01)
PROMPT ===========================================================

-- 5.1 Baseline 1: stored grade is not the grade R5 gives.
--     With the triggers installed this must return no rows.
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score IS NULL THEN NULL
           WHEN e.score >= 90   THEN 'A'
           WHEN e.score >= 80   THEN 'B'
           WHEN e.score >= 70   THEN 'C'
           WHEN e.score >= 60   THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM   enrollments e
       JOIN students s ON s.student_id = e.student_id
       JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    (e.grade IS NULL
        OR e.grade <> CASE
                         WHEN e.score >= 90 THEN 'A'
                         WHEN e.score >= 80 THEN 'B'
                         WHEN e.score >= 70 THEN 'C'
                         WHEN e.score >= 60 THEN 'D'
                         ELSE 'F'
                     END)
ORDER  BY e.enrollment_id;

-- 5.2 Baseline 2: Active enrollments exceed max_students.
--     Must return no rows.
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
       JOIN enrollments e ON e.course_id = c.course_id
WHERE  UPPER(e.status) = 'ACTIVE'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- 5.3 Baseline 3: names or e-mail not in canonical form.
--     Must return no rows.
SELECT s.student_id,
       s.first_name,
       s.last_name,
       s.email,
       CASE
           WHEN s.email IS NULL OR s.email <> LOWER(s.email)
               THEN 'EMAIL'
           WHEN s.first_name IS NULL
                OR s.first_name <> INITCAP(TRIM(s.first_name))
               THEN 'FIRST_NAME'
           WHEN s.last_name IS NULL
                OR s.last_name <> INITCAP(TRIM(s.last_name))
               THEN 'LAST_NAME'
           ELSE 'OTHER'
       END AS problem
FROM   students s
WHERE  s.email IS NULL
   OR  s.email <> LOWER(s.email)
   OR  s.first_name IS NULL
   OR  s.first_name <> INITCAP(TRIM(s.first_name))
   OR  s.last_name IS NULL
   OR  s.last_name <> INITCAP(TRIM(s.last_name))
ORDER  BY s.student_id;

-- 5.4 The three numbers for the report: expect 0, 0, 0.
SELECT
    (SELECT COUNT(*)
     FROM   enrollments e
     WHERE  e.score IS NOT NULL
     AND    (e.grade IS NULL
             OR e.grade <> CASE
                               WHEN e.score >= 90 THEN 'A'
                               WHEN e.score >= 80 THEN 'B'
                               WHEN e.score >= 70 THEN 'C'
                               WHEN e.score >= 60 THEN 'D'
                               ELSE 'F'
                           END)) AS grade_mismatches,
    (SELECT COUNT(*)
     FROM   (SELECT c.course_id
             FROM   courses c
                    JOIN enrollments e ON e.course_id = c.course_id
             WHERE  UPPER(e.status) = 'ACTIVE'
             GROUP  BY c.course_id, c.max_students
             HAVING COUNT(*) > c.max_students)) AS capacity_problems,
    (SELECT COUNT(*)
     FROM   students s
     WHERE  s.email IS NULL
        OR  s.email <> LOWER(s.email)
        OR  s.first_name IS NULL
        OR  s.first_name <> INITCAP(TRIM(s.first_name))
        OR  s.last_name IS NULL
        OR  s.last_name <> INITCAP(TRIM(s.last_name))) AS formatting_problems
FROM dual;

-- A non-zero number here is data that existed before the triggers.
-- The triggers prevent new violations; they do not repair old rows.
-- Say which rows are left and why in I5 of the report.