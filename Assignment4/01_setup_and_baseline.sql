-- =============================================================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- PURPOSE : Phase 0 Setup - REGISTRAR_LOG table & baseline snapshot queries
-- RULES   : R8
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

-- 0.1 Create REGISTRAR_LOG Table & Sequence
BEGIN
   EXECUTE IMMEDIATE 'DROP TABLE REGISTRAR_LOG CASCADE CONSTRAINTS';
EXCEPTION
   WHEN OTHERS THEN NULL;
END;
/

BEGIN
   EXECUTE IMMEDIATE 'DROP SEQUENCE REGISTRAR_LOG_SEQ';
EXCEPTION
   WHEN OTHERS THEN NULL;
END;
/

CREATE SEQUENCE REGISTRAR_LOG_SEQ START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE REGISTRAR_LOG (
    log_id      NUMBER CONSTRAINT pk_registrar_log PRIMARY KEY,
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

-- 0.2 Query 1: Capacity Overview
SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    c.max_students - COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS seats_left,
    ROUND(
        (COUNT(CASE WHEN e.status = 'Active' THEN 1 END) / NULLIF(c.max_students, 0)) * 100, 
        1
    ) AS fill_rate_pct
FROM COURSES c
LEFT JOIN ENROLLMENTS e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC NULLS LAST;

-- 0.2 Query 2: GPA Discrepancy Check (R7 vs Stored GPA)
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    ROUND(LEAST(4.00, AVG(e.score) / 25), 2) AS calculated_gpa,
    ABS(s.gpa - ROUND(LEAST(4.00, AVG(e.score) / 25), 2)) AS diff
FROM STUDENTS s
JOIN ENROLLMENTS e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - ROUND(LEAST(4.00, AVG(e.score) / 25), 2)) > 0.5;

-- 0.2 Query 3: Students Waiting for Grades (Ungraded Courses)
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    (
        SELECT COUNT(*) 
        FROM ENROLLMENTS e 
        WHERE e.student_id = s.student_id AND e.score IS NULL
    ) AS ungraded_courses_count
FROM STUDENTS s
WHERE EXISTS (
    SELECT 1 
    FROM ENROLLMENTS e 
    WHERE e.student_id = s.student_id AND e.score IS NULL
);
