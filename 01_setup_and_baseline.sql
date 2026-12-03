-- ============================================================================
-- File: 01_setup_and_baseline.sql
-- Phase 0: Audit Table Setup and SQL Baseline Queries
--Names: Manirarora Remy 
-- ID:28949
-- ============================================================================

SET SERVEROUTPUT ON;

-- 0.1 Create Sequence and Audit Table
CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE enrollment_audit (
    audit_id      NUMBER PRIMARY KEY,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
    action        CHAR(1) CHECK (action IN ('I', 'U', 'D')),
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     VARCHAR2(2),
    new_grade     VARCHAR2(2),
    changed_by    VARCHAR2(30) DEFAULT USER,
    changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP
);

-- ============================================================================
-- 0.2 SQL Baseline Queries (Save outputs for README and Phase 5 comparison)
-- ============================================================================

-- Query 1: Grade Mismatches (Rule R5)
PROMPT === BASELINE 1: GRADE MISMATCHES ===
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
        ELSE 'F'
    END AS correct_grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND (e.grade IS NULL OR e.grade != CASE 
                                        WHEN e.score >= 90 THEN 'A'
                                        WHEN e.score >= 80 THEN 'B'
                                        WHEN e.score >= 70 THEN 'C'
                                        WHEN e.score >= 60 THEN 'D'
                                        ELSE 'F'
                                    END)
ORDER BY e.enrollment_id;

-- Query 2: Capacity Check (Rule R4)
PROMPT === BASELINE 2: CAPACITY CHECK ===
SELECT 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- Query 3: Formatting Check (Rule R1)
PROMPT === BASELINE 3: STUDENT FORMATTING CHECK ===
SELECT 
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE email != LOWER(email)
   OR first_name != INITCAP(TRIM(first_name))
   OR last_name != INITCAP(TRIM(last_name))
ORDER BY student_id;
