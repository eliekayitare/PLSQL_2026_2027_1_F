------Phase 0 – 01_setup_and_baseline.sql---
CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1;

CREATE TABLE enrollment_audit (
  audit_id       NUMBER PRIMARY KEY,
  enrollment_id  NUMBER,            -- same type as ENROLLMENTS
  student_id     NUMBER,
  course_id      NUMBER,
  action         CHAR(1) CHECK (action IN ('I','U','D')),
  old_status     VARCHAR2(20),
  new_status     VARCHAR2(20),
  old_score      NUMBER(5,2),
  new_score      NUMBER(5,2),
  old_grade      CHAR(1),
  new_grade      CHAR(1),
  changed_by     VARCHAR2(30) DEFAULT USER,
  changed_at     TIMESTAMP    DEFAULT SYSTIMESTAMP
);

-- Baseline 1: grade mismatches
SELECT e.enrollment_id, s.first_name||' '||s.last_name AS student,
       c.course_code, e.score, e.grade AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END AS correct_grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE e.score IS NOT NULL
  AND (e.grade IS NULL OR e.grade <>
       CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END);

-- Baseline 2: capacity
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- Baseline 3: formatting
SELECT student_id, first_name, last_name, email
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name  <> INITCAP(last_name);

