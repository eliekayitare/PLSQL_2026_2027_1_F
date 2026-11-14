-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL Baseline (10 pts)
-- Purpose : creates the audit log (0.1) and captures the three
--           baseline queries the module's results are compared
--           against in Phase 4 (0.2)
-- Objects : table REGISTRAR_LOG, sequence REGISTRAR_LOG_SEQ
-- Rules   : R8 (log table), R7 (GPA check query)
-- Author  : [GIRUMUGISHA UWURUKUNDO Leonce] | ID: [20251SEN473]
-- ===========================================
-- Run as the lecturer user on XEPDB1, before any other script.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON
SET VERIFY OFF


COLUMN course_code        FORMAT A10  HEADING 'CODE'
COLUMN course_name        FORMAT A32  HEADING 'COURSE'
COLUMN max_students       FORMAT 9999 HEADING 'MAX'
COLUMN active_enrollments FORMAT 9999 HEADING 'ACTIVE'
COLUMN seats_left         FORMAT 9999 HEADING 'SEATS'
COLUMN fill_rate_pct      FORMAT 990.9 HEADING 'FILL%'
COLUMN student_name       FORMAT A26  HEADING 'STUDENT'
COLUMN stored_gpa         FORMAT 9.99 HEADING 'STORED'
COLUMN r7_gpa             FORMAT 9.99 HEADING 'R7_GPA'
COLUMN abs_diff           FORMAT 9.99 HEADING 'DIFF'
COLUMN ungraded_courses   FORMAT 9999 HEADING 'UNGRADED'
COLUMN tbl                FORMAT A12  HEADING 'TABLE'
COLUMN status             FORMAT A12  HEADING 'STATUS'
COLUMN cnt                FORMAT 9999 HEADING 'ROWS'


-- ---------------------------------------------------------------
-- 0.0  Pre-flight: confirm the facts the rest of the module depends on.
-- ---------------------------------------------------------------
SELECT 'enrollments' AS tbl, status, COUNT(*) AS cnt
FROM   enrollments
GROUP  BY status
UNION ALL
SELECT 'students', status, COUNT(*)
FROM   students
GROUP  BY status;


SELECT COUNT(*) AS enrollments_now FROM enrollments;

SELECT sequence_name, last_number
FROM   user_sequences
ORDER  BY sequence_name;


-- ---------------------------------------------------------------
-- 0.1  The log table and its sequence  
-- ---------------------------------------------------------------

CREATE TABLE registrar_log (
    log_id      NUMBER          CONSTRAINT pk_registrar_log PRIMARY KEY,
    action      VARCHAR2(30)    NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30)    DEFAULT USER,
    logged_at   DATE            DEFAULT SYSDATE,
    CONSTRAINT ck_registrar_log_action CHECK (
        action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                   'SCORE_REJECTED', 'GPA_UPDATE')
    )
);

COMMENT ON TABLE registrar_log IS
    'Audit trail for the Registrar Module (rule R8).';

CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

-- The log must start empty.
SELECT COUNT(*) AS log_rows FROM registrar_log;

-- Expected shape of the table.
DESC registrar_log;


-- ---------------------------------------------------------------
-- 0.2  Baseline snapshot                  
-- ---------------------------------------------------------------
-- Q1. Course Capacity: Show all courses (including 0 enrollments).
-- Calculate fill rate as a percentage of max_students (1 decimal place, descending).
-- Use UPPER() when filtering 'Active' status to avoid case-sensitivity issues (0.0 output).

WITH active_counts AS (
    SELECT course_id, COUNT(*) AS active_enrollments
    FROM   enrollments
    WHERE  UPPER(status) = 'ACTIVE'
    GROUP  BY course_id
)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       NVL(a.active_enrollments, 0) AS active_enrollments,
       c.max_students - NVL(a.active_enrollments, 0) AS seats_left,
       ROUND(100 * NVL(a.active_enrollments, 0)
             / NULLIF(c.max_students, 0), 1) AS fill_rate_pct
FROM   courses c
       LEFT JOIN active_counts a ON a.course_id = c.course_id
ORDER  BY fill_rate_pct DESC NULLS LAST,
          c.course_code;

-- GPA check: stored GPA against what R7 gives, for students
-- who have at least one graded score. R7 = average graded
-- score / 25, rounded to 2 decimals, capped at 4.00.
-- A NULL stored GPA appears with a NULL difference - it means
-- the GPA was never calculated for a student who has grades.

WITH r7 AS (
    SELECT student_id,
           LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS r7_gpa
    FROM   enrollments
    WHERE  score IS NOT NULL
    GROUP  BY student_id
)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa AS stored_gpa,
       r.r7_gpa,
       ABS(s.gpa - r.r7_gpa) AS abs_diff
FROM   students s
       JOIN r7 r ON r.student_id = s.student_id
WHERE  s.gpa IS NULL
   OR  ABS(s.gpa - r.r7_gpa) > 0.5
ORDER  BY abs_diff DESC NULLS LAST,
          s.student_id;

-- Waiting for grades: students with at least one ungraded
-- enrollment. Uses a subquery and EXISTS, no join.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC,
          s.student_id;

