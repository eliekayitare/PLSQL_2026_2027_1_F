-- ============================================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PHASE : Phase 0 - Setup and SQL Baseline
-- ============================================================================

DROP SEQUENCE registrar_log_seq;
DROP TABLE registrar_log CASCADE CONSTRAINTS;

CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1;

CREATE TABLE registrar_log (
    log_id     NUMBER PRIMARY KEY,
    action     VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30) DEFAULT USER,
    logged_at  DATE DEFAULT SYSDATE,
    CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

-- 0.2 SQL baseline queries

-- Query 1: Capacity overview
-- Shows all courses (even with 0 enrollments) ordered by fill rate descending
SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments,
    c.max_students - COUNT(e.enrollment_id) AS seats_left,
    ROUND((COUNT(e.enrollment_id) / c.max_students) * 100, 1) AS fill_rate_percent
FROM courses c
LEFT JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
GROUP BY c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_percent DESC;

-- Query 2: GPA check
-- Checks students whose stored GPA differs from Rule R7 calculated GPA by > 0.5
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    LEAST(4.00, ROUND(AVG(e.score) / 25, 2)) AS calculated_gpa,
    ABS(s.gpa - LEAST(4.00, ROUND(AVG(e.score) / 25, 2))) AS difference
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(4.00, ROUND(AVG(e.score) / 25, 2))) > 0.5;

-- Query 3: Waiting for grades
-- Uses subquery/EXISTS to find students with ungraded enrollments
SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    (SELECT COUNT(*)
       FROM enrollments e
      WHERE e.student_id = s.student_id
        AND e.score IS NULL
    ) AS ungraded_courses
FROM students s
WHERE EXISTS (
    SELECT 1 
      FROM enrollments e
     WHERE e.student_id = s.student_id
       AND e.score IS NULL
)
ORDER BY s.student_id;