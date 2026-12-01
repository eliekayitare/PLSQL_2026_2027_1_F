-- ===========================================
-- FILE   : 01_setup_and_baseline.sql  (Phase 0)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- Run    : first, in SQL Developer (F5), as the lecturer user in XEPDB1
-- ===========================================
SET SERVEROUTPUT ON

-- 0.1 Audit table and sequence (safe to re-run)
BEGIN EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE enrollment_audit (
    audit_id       NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
    enrollment_id  NUMBER,
    student_id     NUMBER,
    course_id      NUMBER,
    action         CHAR(1)       CONSTRAINT ck_audit_action CHECK (action IN ('I','U','D')),
    old_status     VARCHAR2(20),
    new_status     VARCHAR2(20),
    old_score      NUMBER(5,2),
    new_score      NUMBER(5,2),
    old_grade      VARCHAR2(2),
    new_grade      VARCHAR2(2),
    changed_by     VARCHAR2(30)  DEFAULT USER,
    changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP
);

-- 0.2 Baseline query 1: grade mismatches
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A'
            WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C'
            WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '~') <> CASE WHEN e.score >= 90 THEN 'A'
                                 WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C'
                                 WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F' END
ORDER BY e.enrollment_id;

-- 0.2 Baseline query 2: courses over capacity (an empty result is a valid answer)
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 0.2 Baseline query 3: formatting problems in STUDENTS
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;