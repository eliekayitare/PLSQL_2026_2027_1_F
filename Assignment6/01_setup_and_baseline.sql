-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL baseline
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- 0.1 ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ
-- Created only when missing, so the script can be run again.
-- No foreign key on purpose: an audit row must stay after the
-- enrollment it describes has been deleted.
-- ------------------------------------------------------------
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO   v_count
    FROM   user_tables
    WHERE  table_name = 'ENROLLMENT_AUDIT';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[CREATE TABLE enrollment_audit (
            audit_id       NUMBER        PRIMARY KEY,
            enrollment_id  NUMBER,
            student_id     NUMBER,
            course_id      NUMBER,
            action         CHAR(1),
            old_status     VARCHAR2(20),
            new_status     VARCHAR2(20),
            old_score      NUMBER(5,2),
            new_score      NUMBER(5,2),
            old_grade      VARCHAR2(2),
            new_grade      VARCHAR2(2),
            changed_by     VARCHAR2(30)  DEFAULT USER,
            changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP,
            CONSTRAINT enrollment_audit_action_ck CHECK (action IN ('I', 'U', 'D'))
        )]';
        DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT already exists: kept as it is.');
    END IF;

    SELECT COUNT(*)
    INTO   v_count
    FROM   user_sequences
    WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
        DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ already exists: kept as it is.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- 0.2 SQL baseline: how clean is the data before any trigger exists?
-- These three queries are run again at the end (script 07).
-- ------------------------------------------------------------

-- Query 1: Grade mismatches. Every graded enrollment whose stored
-- grade is not the grade that rule R5 gives for its score.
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

-- Query 2: Capacity check. Courses with more Active enrollments than
-- max_students. An empty result ("no rows selected") is a valid answer.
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

-- Query 3: Formatting check. Students whose e-mail is not in lower case
-- or whose first or last name is not in proper case.
SELECT student_id,
       first_name,
       last_name,
       email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;
