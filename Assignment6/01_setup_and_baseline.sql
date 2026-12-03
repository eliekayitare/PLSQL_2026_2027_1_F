-- ============================================================
-- Assignment 6 | Phase 0 : Setup and SQL baseline
-- Schema   : lecturer @ XEPDB1
-- Author   : Uwera Justine | ID: 28866
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- 0.1 Audit table and sequence (re-runnable: drops old copies first)
-- ------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -2289 THEN RAISE; END IF;
END;
/

CREATE TABLE enrollment_audit (
  audit_id       NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
  enrollment_id  NUMBER,
  student_id     NUMBER,
  course_id      NUMBER,
  action         CHAR(1)       CONSTRAINT ck_enr_audit_action CHECK (action IN ('I','U','D')),
  old_status     VARCHAR2(20),
  new_status     VARCHAR2(20),
  old_score      NUMBER(5,2),
  new_score      NUMBER(5,2),
  old_grade      VARCHAR2(2),
  new_grade      VARCHAR2(2),
  changed_by     VARCHAR2(30)  DEFAULT USER,
  changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- ------------------------------------------------------------
-- 0.2 SQL baseline (run BEFORE any trigger exists; keep the output)
-- ------------------------------------------------------------

PROMPT === Baseline 1: grade mismatches (rule R5) ===
SELECT x.enrollment_id, x.student_name, x.course_code,
       x.score, x.stored_grade, x.correct_grade
FROM (
  SELECT e.enrollment_id,
         s.first_name || ' ' || s.last_name AS student_name,
         c.course_code,
         e.score,
         e.grade AS stored_grade,
         CASE WHEN e.score >= 90 THEN 'A'
              WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C'
              WHEN e.score >= 60 THEN 'D'
              ELSE 'F'
         END AS correct_grade
  FROM   enrollments e
  JOIN   students s ON s.student_id = e.student_id
  JOIN   courses  c ON c.course_id  = e.course_id
  WHERE  e.score IS NOT NULL
) x
WHERE x.stored_grade IS NULL OR x.stored_grade <> x.correct_grade
ORDER BY x.enrollment_id;

PROMPT === Baseline 2: courses over capacity (rule R4) ===
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

PROMPT === Baseline 3: formatting problems in STUDENTS (rule R1) ===
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;
