
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - Setup audit table and baseline queries
-- Author  : Uwase Quesie 
 ID: 29208


SET SERVEROUTPUT ON;

-- 0.1 Create the Audit Table and Sequence
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -2289 THEN RAISE; END IF;
END;
/

CREATE TABLE enrollment_audit (
  audit_id      NUMBER PRIMARY KEY,
  enrollment_id NUMBER,
  student_id    NUMBER,
  course_id     NUMBER,
  action        CHAR(1) CHECK (action IN ('I', 'U', 'D')),
  old_status    VARCHAR2(20),
  new_status    VARCHAR2(20),
  old_score     NUMBER,
  new_score     NUMBER,
  old_grade     VARCHAR2(2),
  new_grade     VARCHAR2(2),
  changed_by    VARCHAR2(30) DEFAULT USER,
  changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1;

-- 0.2 Baseline Queries

-- Query 1: Grade mismatches
-- Finds enrollments where the stored grade doesn't match the score.
PROMPT --- Query 1: Grade Mismatches ---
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
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND e.grade != CASE 
                   WHEN e.score >= 90 THEN 'A'
                   WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C'
                   WHEN e.score >= 60 THEN 'D'
                   ELSE 'F'
                 END;

-- Query 2: Capacity check
-- Finds courses that have more active enrollments than max_students.
PROMPT --- Query 2: Capacity Check ---
SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- Query 3: Formatting check
-- Finds students with improperly formatted names or emails.
PROMPT --- Query 3: Formatting Check ---
SELECT student_id, first_name, last_name, email
FROM students
WHERE first_name != INITCAP(first_name) 
   OR last_name != INITCAP(last_name)
   OR email != LOWER(email);