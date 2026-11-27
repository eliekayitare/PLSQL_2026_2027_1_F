-- =====================================================
-- 01_setup_and_baseline.sql  |  Phase 0
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON

-- ---------- 0.1  Clean re-run (safe on a fresh database) ----------
-- Drop the old objects only if they exist; ignore "does not exist" errors.
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN RAISE; END IF;   -- -942 = table does not exist
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -2289 THEN RAISE; END IF;  -- -2289 = sequence does not exist
END;
/

-- ---------- 0.1  Audit table + sequence ----------
CREATE TABLE enrollment_audit (
  audit_id       NUMBER        CONSTRAINT enrollment_audit_pk PRIMARY KEY,
  enrollment_id  NUMBER,
  student_id     NUMBER,
  course_id      NUMBER,
  action         CHAR(1)       CONSTRAINT enrollment_audit_action_ck
                               CHECK (action IN ('I','U','D')),
  old_status     VARCHAR2(20), -- same type as enrollments.status
  new_status     VARCHAR2(20),
  old_score      NUMBER(5,2),  -- same type as enrollments.score
  new_score      NUMBER(5,2),
  old_grade      VARCHAR2(2),  -- same type as enrollments.grade
  new_grade      VARCHAR2(2),
  changed_by     VARCHAR2(30)  DEFAULT USER,
  changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- ---------- 0.2  Baseline query 1: grade mismatches ----------
-- Graded = has a score. Correct grade follows rule R5.
SELECT e.enrollment_id,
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
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    ( e.grade IS NULL                          -- missing grade also counts
         OR e.grade <> CASE
                         WHEN e.score >= 90 THEN 'A'
                         WHEN e.score >= 80 THEN 'B'
                         WHEN e.score >= 70 THEN 'C'
                         WHEN e.score >= 60 THEN 'D'
                         ELSE 'F'
                       END )
ORDER  BY e.enrollment_id;

-- ---------- 0.2  Baseline query 2: capacity check ----------
-- Courses with more Active enrollments than seats (empty result is OK).
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- ---------- 0.2  Baseline query 3: formatting check ----------
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER  BY student_id;

