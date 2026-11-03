-- ===========================================
-- PHASE 0: Setup and SQL Baseline
-- Author : Nsabimana Gervais | ID: 29193
-- ===========================================

-- 0.1 Create REGISTRAR_LOG table and sequence
CREATE TABLE registrar_log (
    log_id      NUMBER PRIMARY KEY,
    action      VARCHAR2(30) NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30) DEFAULT USER,
    logged_at   DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_log_action CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

-- 0.2 SQL Baseline

-- Query 1: Capacity overview
SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    (c.max_students - COUNT(CASE WHEN e.status = 'Active' THEN 1 END)) AS seats_left,
    ROUND((COUNT(CASE WHEN e.status = 'Active' THEN 1 END) / c.max_students) * 100, 1) AS fill_rate_percent
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_percent DESC, c.course_code;

-- Query 2: GPA check - students whose stored GPA differs by more than 0.5
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    ROUND((AVG(e.score) / 25), 2) AS calculated_gpa,
    ROUND(ABS(s.gpa - ROUND((AVG(e.score) / 25), 2)), 2) AS difference
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - ROUND((AVG(e.score) / 25), 2)) > 0.5
ORDER BY difference DESC;

-- Query 3: Waiting for grades
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name, COUNT(*) AS ungraded_courses
FROM students s
WHERE EXISTS (
    SELECT 1 
    FROM enrollments e 
    WHERE e.student_id = s.student_id 
    AND e.score IS NULL
)
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY ungraded_courses DESC, s.student_id;
