-- ============================================================================
-- File: 01_setup_and_baseline.sql
-- Phase 0: Setup and SQL Baseline
-- ============================================================================

-- 0.1 Create ENROLLMENT_AUDIT table and sequence
CREATE TABLE enrollment_audit (
    audit_id       NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
    enrollment_id  NUMBER        NOT NULL,
    student_id     NUMBER        NOT NULL,
    course_id      NUMBER        NOT NULL,
    action         CHAR(1)       NOT NULL
        CONSTRAINT chk_enrollment_audit_action CHECK (action IN ('I', 'U', 'D')),
    old_status     VARCHAR2(20),
    new_status     VARCHAR2(20),
    old_score      NUMBER(5,2),
    new_score      NUMBER(5,2),
    old_grade      VARCHAR2(2),
    new_grade      VARCHAR2(2),
    changed_by     VARCHAR2(30)  DEFAULT USER NOT NULL,
    changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE SEQUENCE enrollment_audit_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;


-- 0.2 Baseline Query 1: Grade mismatches on graded enrollments (Rule R5)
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
JOIN courses c  ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'NULL') <> CASE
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
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

-- 0.2 Baseline Query 3: Student name and email formatting check
SELECT
    student_id,
    first_name,
    last_name,
    email,
    status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name)
ORDER BY student_id;