-- ===========================================
-- SCRIPT : 01_setup_and_baseline.sql (Phase 0)
-- Purpose: ENROLLMENT_AUDIT table + sequence, SQL baseline (before any trigger)
-- Author  : Nadia Niyompano | ID: 29124
-- ASSUMED COLUMNS (adjust to your schema):
--   STUDENTS(student_id, first_name, last_name, email, status, gpa)
--   COURSES(course_id, course_code, course_name, credits, max_students, department)
--   ENROLLMENTS(enrollment_id, student_id, course_id, enrollment_date, status, score, grade)
-- NOTE: change the audit column types below to match ENROLLMENTS exactly.
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- 0.1 Audit table and sequence (created only when missing)
DECLARE
v_n NUMBER;
BEGIN
SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
IF v_n = 0 THEN
EXECUTE IMMEDIATE '
CREATE TABLE enrollment_audit (
audit_id  NUMBER PRIMARY KEY,
enrollment_id NUMBER,
student_id  NUMBER,
course_id  NUMBER,
action  CHAR(1) NOT NULL
CONSTRAINT chk_enraudit_action CHECK (action IN (''I'',''U'',''D'')),
old_status  VARCHAR2(20),
new_status  VARCHAR2(20),
old_score  NUMBER,
new_score  NUMBER,
old_grade  VARCHAR2(5),
new_grade  VARCHAR2(5),
changed_by  VARCHAR2(30) DEFAULT USER,
changed_at TIMESTAMP DEFAULT SYSTIMESTAMP)';
END IF;
SELECT COUNT(*) INTO v_n FROM user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
IF v_n = 0 THEN
EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
END IF;
END;
/

-- 0.2 (a) Grade mismatches (correct grade computed with CASE, rule R5)
SELECT * FROM  (SELECT e.enrollment_id,
s.first_name || ' ' || s.last_name AS student_name, c.course_code, e.score,
e.grade AS stored_grade,
CASE WHEN e.score >= 90 THEN 'A'
WHEN e.score >= 80 THEN 'B'
WHEN e.score >= 70 THEN 'C'
WHEN e.score >= 60 THEN 'D'
ELSE 'F' END AS correct_grade
FROM   enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL)
WHERE  NVL(stored_grade, '~') <> correct_grade
ORDER  BY enrollment_id;

-- 0.2 (b) Capacity check (an empty result is valid - say so in the report)
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM  courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 0.2 (c) Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
OR  first_name <> INITCAP(first_name)
OR  last_name  <> INITCAP(last_name);
