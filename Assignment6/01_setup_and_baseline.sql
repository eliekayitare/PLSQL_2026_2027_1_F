
-- =====================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- Course: INSY 8311 - Database Development with PL/SQL
-- Assignment 6: Guarding the Registrar Data - Triggers
-- Phase 0: Setup and SQL Baseline
-- Student Name: Umuhire Sangwa Thania
-- Student ID: 29314
-- File: 01_setup_and_baseline.sql
-- =====================================================


-- =====================================================
-- 0.1 CREATE ENROLLMENT AUDIT TABLE
-- Purpose: Store changes made to enrollments.
-- Rule: R7
-- =====================================================

CREATE TABLE enrollment_audit (
    audit_id NUMBER PRIMARY KEY,
    enrollment_id NUMBER,
    student_id NUMBER,
    course_id NUMBER,
    action CHAR(1),
    old_status VARCHAR2(20),
    new_status VARCHAR2(20),
    old_score NUMBER(5,2),
    new_score NUMBER(5,2),
    old_grade VARCHAR2(2),
    new_grade VARCHAR2(2),
    changed_by VARCHAR2(30) DEFAULT USER,
    changed_at TIMESTAMP DEFAULT SYSTIMESTAMP,

    CONSTRAINT enrollment_audit_action_ck
    CHECK (action IN ('I', 'U', 'D'))
);


-- =====================================================
-- CREATE AUDIT SEQUENCE
-- Purpose: Generate unique audit IDs.
-- =====================================================

CREATE SEQUENCE enrollment_audit_seq
START WITH 1
INCREMENT BY 1;


-- =====================================================
-- 0.2 SQL BASELINE QUERIES
-- Purpose: Check existing data before creating triggers.
-- =====================================================


-- =====================================================
-- QUERY 1: GRADE MISMATCHES
-- Purpose: Find grades that do not match their scores.
-- Rule: R5
-- =====================================================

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
JOIN students s
    ON e.student_id = s.student_id
JOIN courses c
    ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
AND (
    e.grade IS NULL
    OR e.grade <> CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END
);


-- =====================================================
-- QUERY 2: COURSE CAPACITY CHECK
-- Purpose: Find courses exceeding their maximum seats.
-- Rule: R4
-- =====================================================

SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;


-- =====================================================
-- QUERY 3: STUDENT FORMATTING CHECK
-- Purpose: Find incorrectly formatted names and emails.
-- Rule: R1
-- =====================================================

SELECT
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name);


-- =====================================================
-- VERIFY AUDIT OBJECTS
-- Purpose: Confirm table and sequence were created.
-- =====================================================

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name IN (
    'ENROLLMENT_AUDIT',
    'ENROLLMENT_AUDIT_SEQ'
)
ORDER BY object_name;


-- =====================================================
-- END OF PHASE 0
-- =====================================================
