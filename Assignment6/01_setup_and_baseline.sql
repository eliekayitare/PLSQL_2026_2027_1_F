-- ===========================================
-- Assignment 6 - Phase 0: Setup and SQL Baseline
-- Author : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================

-- 0.1: Audit table (column types must match ENROLLMENTS, verify with
-- the USER_TAB_COLUMNS query and adjust below if they differ)
CREATE TABLE enrollment_audit (
    audit_id      NUMBER        PRIMARY KEY,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
    action        CHAR(1)       CONSTRAINT ck_enr_audit_action
                                CHECK (action IN ('I','U','D')),
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     VARCHAR2(2),
    new_grade     VARCHAR2(2),
    changed_by    VARCHAR2(30)  DEFAULT USER,
    changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1;

-- ===========================================
-- 0.2: SQL BASELINE (run before any trigger exists)
-- ===========================================

-- Query 1: Grade mismatches
SELECT enrollment_id, student_name, course_code,
       score, stored_grade, correct_grade
  FROM (SELECT e.enrollment_id,
               s.first_name || ' ' || s.last_name AS student_name,
               c.course_code,
               e.score,
               e.grade AS stored_grade,
               CASE
                   WHEN e.score >= 90 THEN 'A'
                   WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C'
                   WHEN e.score >= 60 THEN 'D'
                   WHEN e.score IS NOT NULL THEN 'F'
               END AS correct_grade
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
          JOIN courses  c ON c.course_id  = e.course_id
         WHERE e.score IS NOT NULL OR e.grade IS NOT NULL)
 WHERE LNNVL(stored_grade = correct_grade)
 ORDER BY enrollment_id;

-- Query 2: Capacity check (an empty result is a valid answer)
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(e.enrollment_id) AS active_count
  FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- Query 3: Formatting check
SELECT student_id, first_name, last_name, email, status
  FROM students
 WHERE email      <> LOWER(email)
    OR first_name <> INITCAP(first_name)
    OR last_name  <> INITCAP(last_name);