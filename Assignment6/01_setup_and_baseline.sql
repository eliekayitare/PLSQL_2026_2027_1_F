
-- =========================================================
-- AUCA - DEPARTMENT OF INFORMATION TECHNOLOGY
-- INSY 8311: DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA
-- PHASE 0: SETUP AND SQL BASELINE
-- Author: Melissa Fred
-- Student ID: 20251SEN184
-- =========================================================


-- =========================================================
-- 0.1 CREATE ENROLLMENT_AUDIT TABLE
-- =========================================================

CREATE TABLE enrollment_audit (
    audit_id       NUMBER PRIMARY KEY,
    enrollment_id  NUMBER,
    student_id     NUMBER,
    course_id      NUMBER,
    action         CHAR(1) CHECK (action IN ('I', 'U', 'D')),
    old_status     VARCHAR2(20),
    new_status     VARCHAR2(20),
    old_score      NUMBER(5,2),
    new_score      NUMBER(5,2),
    old_grade      VARCHAR2(2),
    new_grade      VARCHAR2(2),
    changed_by     VARCHAR2(30) DEFAULT USER,
    changed_at     TIMESTAMP DEFAULT SYSTIMESTAMP
);


-- =========================================================
-- CREATE ENROLLMENT_AUDIT_SEQ
-- =========================================================

CREATE SEQUENCE enrollment_audit_seq
START WITH 1
INCREMENT BY 1
NOCACHE;


-- =========================================================
-- 0.2 BASELINE QUERIES
-- =========================================================


-- ---------------------------------------------------------
-- QUERY 1: GRADE MISMATCHES
-- Identify enrollments whose stored grade does not match
-- the grade calculated from their score.
-- ---------------------------------------------------------

SELECT
    e.enrollment_id,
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
        ELSE NULL
    END AS correct_grade
FROM enrollments e
JOIN students s
    ON e.student_id = s.student_id
JOIN courses c
    ON e.course_id = c.course_id
WHERE e.grade IS NOT NULL
  AND NVL(e.grade, '~') <>
      NVL(
          CASE
              WHEN e.score >= 90 THEN 'A'
              WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C'
              WHEN e.score >= 60 THEN 'D'
              WHEN e.score IS NOT NULL THEN 'F'
              ELSE NULL
          END,
          '~'
      )
ORDER BY e.enrollment_id;


-- ---------------------------------------------------------
-- QUERY 2: COURSE CAPACITY CHECK
-- Identify courses whose Active enrollments exceed
-- their maximum student capacity.
-- ---------------------------------------------------------

SELECT
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;


-- ---------------------------------------------------------
-- QUERY 3: STUDENT FORMATTING CHECK
-- Identify students whose names are not in proper case
-- or whose email addresses are not in lowercase.
-- ---------------------------------------------------------

SELECT
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name))
   OR email <> LOWER(email)
ORDER BY student_id;


-- =========================================================
-- END OF PHASE 0
-- =========================================================
