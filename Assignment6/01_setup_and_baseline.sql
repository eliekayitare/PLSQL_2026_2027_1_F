-- ============================================================================
-- FILE: 01_setup_and_baseline.sql
-- Purpose: Create ENROLLMENT_AUDIT & sequence; run pre-trigger data baseline
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

SET SERVEROUTPUT ON;

-- 0.1 Audit table and sequence
CREATE TABLE enrollment_audit (
    audit_id      NUMBER PRIMARY KEY,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
    action        CHAR(1) NOT NULL CHECK (action IN ('I', 'U', 'D')),
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     VARCHAR2(2),
    new_grade     VARCHAR2(2),
    changed_by    VARCHAR2(30) DEFAULT USER,
    changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- 0.2a Grade mismatches (stored grade vs R5 score rule using CASE)
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score IS NULL THEN NULL
           WHEN ROUND(e.score / 0.5) * 0.5 >= 90 THEN 'A'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 80 THEN 'B'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 70 THEN 'C'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
  FROM enrollments e
  JOIN students s ON e.student_id = s.student_id
  JOIN courses c  ON e.course_id = c.course_id
 WHERE e.score IS NOT NULL
   AND NVL(e.grade, 'X') <> CASE
           WHEN ROUND(e.score / 0.5) * 0.5 >= 90 THEN 'A'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 80 THEN 'B'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 70 THEN 'C'
           WHEN ROUND(e.score / 0.5) * 0.5 >= 60 THEN 'D'
           ELSE 'F'
       END
 ORDER BY e.enrollment_id;

-- 0.2b Capacity check (Active enrollments > max_students)
SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
  FROM courses c
  JOIN enrollments e
    ON c.course_id = e.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
 ORDER BY c.course_code;

-- 0.2c Formatting check (email not lower, or first/last name not INITCAP)
SELECT s.student_id,
       s.first_name,
       s.last_name,
       s.email
  FROM students s
 WHERE s.email <> LOWER(s.email)
    OR s.first_name <> INITCAP(s.first_name)
    OR s.last_name <> INITCAP(s.last_name)
 ORDER BY s.student_id;