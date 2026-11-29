-- ===========================================
-- Assignment 6 - Phase 0: Setup and SQL baseline
-- Author : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 0.1 Drop the audit objects if they exist, so the script can be re-run
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE <> -942 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE <> -2289 THEN RAISE; END IF;
END;
/

-- 0.1 Audit table (types match ENROLLMENTS) and its sequence
CREATE TABLE enrollment_audit (
  audit_id       NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
  enrollment_id  NUMBER,
  student_id     NUMBER,
  course_id      NUMBER,
  action         CHAR(1)       NOT NULL
                 CONSTRAINT ck_audit_action CHECK (action IN ('I','U','D')),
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

-- 0.2a Grade mismatches: stored grade differs from the grade R5 gives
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
AND    NVL(e.grade,'?') <> CASE WHEN e.score >= 90 THEN 'A'
                                WHEN e.score >= 80 THEN 'B'
                                WHEN e.score >= 70 THEN 'C'
                                WHEN e.score >= 60 THEN 'D'
                                ELSE 'F' END
ORDER BY e.enrollment_id;

-- 0.2b Capacity check: courses with more Active enrollments than max_students
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 0.2c Formatting check: e-mail not lower case, names not in proper case
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name);
