SET SERVEROUTPUT ON;
-- ============================================================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- PURPOSE : Phase 0 Setup (REGISTRAR_LOG table & sequence) and Baseline Queries
-- MODULE  : AUCA Registrar Module
-- RULES   : R1 - R9 (Baseline validation)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- TASK 0.1: Create Sequence and REGISTRAR_LOG Table
-- ----------------------------------------------------------------------------

-- Drop existing objects safely for clean re-runs
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE registrar_log CASCADE CONSTRAINTS';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -2289 THEN RAISE; END IF;
END;
/

-- Create primary key sequence starting at 1
CREATE SEQUENCE registrar_log_seq 
    START WITH 1 
    INCREMENT BY 1 
    NOCACHE;

-- Create the audit log table
CREATE TABLE registrar_log (
    log_id      NUMBER PRIMARY KEY,
    action      VARCHAR2(30) NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30) DEFAULT USER,
    logged_at   DATE DEFAULT SYSDATE,
    CONSTRAINT chk_log_action CHECK (
        action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
    )
);

COMMENT ON TABLE registrar_log IS 'Audit trail table recording all registrar transactions and rejections (Rule R8)';


-- ----------------------------------------------------------------------------
-- TASK 0.2: SQL Baseline Snapshot Queries
-- ----------------------------------------------------------------------------

-- Query 1: Capacity Overview
-- For every course: course code, course name, max_students, active enrollments,
-- seats left, and fill rate in percent (1 decimal place).
-- Courses with zero enrollments appear. Ordered by fill rate, highest first.
SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments,
    c.max_students - COUNT(e.enrollment_id) AS seats_left,
    ROUND((COUNT(e.enrollment_id) / c.max_students) * 100, 1) AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e 
    ON c.course_id = e.course_id 
   AND e.status = 'Active'
GROUP BY 
    c.course_code, 
    c.course_name, 
    c.max_students
ORDER BY 
    fill_rate_pct DESC, 
    c.course_code ASC;


-- Query 2: GPA Check
-- Students whose stored GPA differs by more than 0.5 from the GPA that rule R7
-- would calculate for them, showing stored GPA and calculated GPA side by side.
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    LEAST(ROUND((AVG(e.score) / 25), 2), 4.00) AS calculated_gpa,
    ROUND(ABS(s.gpa - LEAST(ROUND((AVG(e.score) / 25), 2), 4.00)), 2) AS gpa_difference
FROM students s
JOIN enrollments e 
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY 
    s.student_id, 
    s.first_name, 
    s.last_name, 
    s.gpa
HAVING ABS(s.gpa - LEAST(ROUND((AVG(e.score) / 25), 2), 4.00)) > 0.5
ORDER BY 
    gpa_difference DESC;


-- Query 3: Waiting for Grades
-- Students who have at least one enrollment without a score, along with the
-- count of ungraded courses. Implemented using EXISTS and scalar subquery (no JOIN).
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.email,
    (
        SELECT COUNT(*)
        FROM enrollments e_sub
        WHERE e_sub.student_id = s.student_id
          AND e_sub.score IS NULL
    ) AS ungraded_courses_count
FROM students s
WHERE EXISTS (
    SELECT 1 
    FROM enrollments e 
    WHERE e.student_id = s.student_id 
      AND e.score IS NULL
)
ORDER BY 
    ungraded_courses_count DESC, 
    s.student_id ASC;
    