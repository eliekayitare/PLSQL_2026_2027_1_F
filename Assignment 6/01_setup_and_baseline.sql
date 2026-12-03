SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 0: Setup and SQL Baseline (INSY 8311 - Assignment 6)
-- ============================================================================

-- 0.1 Create ENROLLMENT_AUDIT table and ENROLLMENT_AUDIT_SEQ sequence
CREATE TABLE enrollment_audit (
    audit_id      NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
    action        CHAR(1)       CONSTRAINT ck_enrollment_audit_action
                                CHECK (action IN ('I', 'U', 'D')),
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5, 2),
    new_score     NUMBER(5, 2),
    old_grade     VARCHAR2(2),
    new_grade     VARCHAR2(2),
    changed_by    VARCHAR2(30)  DEFAULT USER NOT NULL,
    changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE SEQUENCE enrollment_audit_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

-- 0.2 Baseline Query 1: Grade mismatches against Rule R5 score cutoffs
SELECT
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade AS stored_grade,
    CASE
        WHEN e.score IS NULL THEN NULL
        WHEN e.score >= 90   THEN 'A'
        WHEN e.score >= 80   THEN 'B'
        WHEN e.score >= 70   THEN 'C'
        WHEN e.score >= 60   THEN 'D'
        ELSE 'F'
    END AS correct_grade
FROM enrollments e
JOIN students s
  ON s.student_id = e.student_id
JOIN courses c
  ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '##') <> CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END
ORDER BY e.enrollment_id;

-- 0.2 Baseline Query 2: Capacity check (Active enrollments > max_students)
SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
  ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

-- 0.2 Baseline Query 3: Student formatting check (email, first_name, last_name)
SELECT
    student_id,
    first_name,
    INITCAP(TRIM(first_name)) AS expected_first_name,
    last_name,
    INITCAP(TRIM(last_name))  AS expected_last_name,
    email,
    LOWER(TRIM(email))        AS expected_email
FROM students
WHERE email      <> LOWER(TRIM(email))
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name  <> INITCAP(TRIM(last_name))
ORDER BY student_id;
