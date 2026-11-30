-- =============================================================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- PURPOSE : Phase 0 - ENROLLMENT_AUDIT table/sequence & pre-trigger SQL baseline
-- RULES   : R7
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

-- 0.1 Create ENROLLMENT_AUDIT table and ENROLLMENT_AUDIT_SEQ
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE ENROLLMENT_AUDIT CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE ENROLLMENT_AUDIT_SEQ';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

CREATE SEQUENCE ENROLLMENT_AUDIT_SEQ START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE ENROLLMENT_AUDIT (
    audit_id      NUMBER CONSTRAINT pk_enrollment_audit PRIMARY KEY,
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
    CONSTRAINT chk_audit_action CHECK (action IN ('I', 'U', 'D'))
);

-- 0.2 Query 1: Grade Mismatches (Stored grade vs Rule R5 CASE grade)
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
FROM ENROLLMENTS e
JOIN STUDENTS s ON e.student_id = s.student_id
JOIN COURSES c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'X') <> CASE 
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
      END
ORDER BY e.enrollment_id;

-- 0.2 Query 2: Capacity Check (Active enrollments > max_students)
SELECT 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM COURSES c
JOIN ENROLLMENTS e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_code;

-- 0.2 Query 3: Student Formatting Check (Email not lowercase or names not INITCAP)
SELECT 
    student_id,
    first_name,
    last_name,
    email
FROM STUDENTS
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name))
ORDER BY student_id;