-- ============================================================
-- File   : 01_setup_and_baseline.sql
-- Phase  : 0 - Setup and SQL Baseline
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Run as : lecturer user, XEPDB1
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- 0.1 Audit table and sequence
-- (data types of the copied columns must match ENROLLMENTS)
-- ------------------------------------------------------------
CREATE TABLE enrollment_audit (
    audit_id       NUMBER         PRIMARY KEY,
    enrollment_id  NUMBER,
    student_id     NUMBER,
    course_id      NUMBER,
    action         CHAR(1)        NOT NULL
                   CONSTRAINT chk_audit_action CHECK (action IN ('I','U','D')),
    old_status     VARCHAR2(20),
    new_status     VARCHAR2(20),
    old_score      NUMBER(5,2),
    new_score      NUMBER(5,2),
    old_grade      VARCHAR2(2),
    new_grade      VARCHAR2(2),
    changed_by     VARCHAR2(30)   DEFAULT USER,
    changed_at     TIMESTAMP      DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- Verify the structure
DESC enrollment_audit

SELECT sequence_name, min_value, increment_by, last_number
FROM   user_sequences
WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';

-- ------------------------------------------------------------
-- 0.2 SQL baseline (run again in 07_trigger_management.sql)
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
-- An empty result is a valid answer.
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

