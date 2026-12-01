
-- ============================================================
-- - Triggers
-- Phase 0: Setup and SQL Baseline

-- ============================================================

SET SERVEROUTPUT ON;
SET FEEDBACK ON;

-- ============================================================
-- STEP 0.1: CREATE ENROLLMENT_AUDIT TABLE
-- ============================================================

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

-- Create sequence for audit IDs
CREATE SEQUENCE enrollment_audit_seq
START WITH 1
INCREMENT BY 1
NOCACHE
NOCYCLE;

-- Verify table and sequence
SELECT table_name
FROM user_tables
WHERE table_name = 'ENROLLMENT_AUDIT';

SELECT sequence_name
FROM user_sequences
WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';


-- ============================================================
-- STEP 0.2: BASELINE QUERY 1 - GRADE MISMATCHES
-- ============================================================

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
    ON s.student_id = e.student_id
JOIN courses c
    ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'X') <>
      CASE
          WHEN e.score >= 90 THEN 'A'
          WHEN e.score >= 80 THEN 'B'
          WHEN e.score >= 70 THEN 'C'
          WHEN e.score >= 60 THEN 'D'
          ELSE 'F'
      END
ORDER BY e.enrollment_id;


-- ============================================================
-- BASELINE QUERY 2 - COURSE CAPACITY CHECK
-- ============================================================

SELECT
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
    ON e.course_id = c.course_id
WHERE UPPER(e.status) = 'ACTIVE'
GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_code;


-- ============================================================
-- BASELINE QUERY 3 - STUDENT FORMATTING CHECK
-- ============================================================

SELECT
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name)
   OR email <> LOWER(email)
ORDER BY student_id;

-- ============================================================
-- END OF PHASE 0
-- ============================================================
