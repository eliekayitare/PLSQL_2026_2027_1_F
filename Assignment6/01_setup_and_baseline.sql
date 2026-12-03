-- ============================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PROJECT: Guarding the Registrar Data - Triggers
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 0 - Setup and SQL Baseline
-- ============================================================

SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- Task 0.1: Audit Table and Sequence (Rule R7)
-- Creates ENROLLMENT_AUDIT with matching data types from
-- ENROLLMENTS and ENROLLMENT_AUDIT_SEQ starting at 1.
-- ------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

CREATE SEQUENCE enrollment_audit_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

CREATE TABLE enrollment_audit (
    audit_id      NUMBER,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
    action        CHAR(1) NOT NULL,
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     VARCHAR2(2),
    new_grade     VARCHAR2(2),
    changed_by    VARCHAR2(30) DEFAULT USER,
    changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP,
    CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id),
    CONSTRAINT chk_audit_action CHECK (action IN ('I', 'U', 'D'))
);

-- ------------------------------------------------------------
-- Task 0.2: SQL Baseline Data Quality Checks
-- ------------------------------------------------------------

-- Baseline Query 1: Grade Mismatches (Rule R5)
-- Finds every graded enrollment whose stored grade does not match
-- the letter grade calculated from its score using CASE.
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
FROM 
    enrollments e
JOIN 
    students s ON e.student_id = s.student_id
JOIN 
    courses c ON e.course_id = c.course_id
WHERE 
    e.score IS NOT NULL
  AND NVL(e.grade, 'X') != 
      CASE 
          WHEN e.score >= 90 THEN 'A'
          WHEN e.score >= 80 THEN 'B'
          WHEN e.score >= 70 THEN 'C'
          WHEN e.score >= 60 THEN 'D'
          ELSE 'F'
      END
ORDER BY 
    e.enrollment_id ASC;


-- Baseline Query 2: Capacity Check (Rule R4)
-- Finds any course whose number of Active enrollments exceeds max_students.
SELECT 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM 
    courses c
JOIN 
    enrollments e ON c.course_id = e.course_id
WHERE 
    e.status = 'Active'
GROUP BY 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
HAVING 
    COUNT(e.enrollment_id) > c.max_students
ORDER BY 
    c.course_code ASC;


-- Baseline Query 3: Formatting Check (Rule R1)
-- Finds any student whose email is not lowercase or whose first/last
-- name is not in proper case (INITCAP).
SELECT 
    student_id,
    first_name,
    last_name,
    email
FROM 
    students
WHERE 
    email != LOWER(email)
   OR first_name != INITCAP(first_name)
   OR last_name != INITCAP(last_name)
ORDER BY 
    student_id ASC;