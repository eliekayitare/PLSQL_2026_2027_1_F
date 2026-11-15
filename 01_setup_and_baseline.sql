
NAMES: NIYOYITA Larissa Daniella
ID: 29556

DROP TABLE registrar_log CASCADE CONSTRAINTS;
DROP SEQUENCE registrar_log_seq;

CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,
    CONSTRAINT chk_action CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1;

SELECT sequence_name FROM user_sequences WHERE sequence_name LIKE '%ENROLL%';
-- =========================================================
-- Phase 0.2 Query 1: Capacity Overview
-- Shows: course code, name, max_students, active enrollments, 
--        seats left, and fill rate in percent.
-- Courses with no enrollments must appear.
-- Ordered by fill rate, highest first.
-- =========================================================

SELECT c.course_code, 
       c.course_name, 
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id) AS seats_left,
       ROUND((COUNT(e.enrollment_id) / c.max_students) * 100, 1) AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id 
                       AND e.status = 'Active'
GROUP BY c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC;

-- =========================================================
-- Phase 0.2 Query 2: GPA Check
-- Shows: students whose stored GPA differs by more than 
--        0.5 from the GPA that rule R7 would give them.
-- Displays both stored and calculated GPAs side by side.
-- =========================================================

SELECT s.student_id, 
       s.first_name, 
       s.last_name, 
       s.gpa AS stored_gpa,
       ROUND(AVG(CASE e.grade 
                   WHEN 'A' THEN 4.0 WHEN 'B' THEN 3.0 
                   WHEN 'C' THEN 2.0 WHEN 'D' THEN 1.0 
                   WHEN 'F' THEN 0.0 END), 2) AS calculated_gpa
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.grade IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - AVG(CASE e.grade 
                         WHEN 'A' THEN 4.0 WHEN 'B' THEN 3.0 
                         WHEN 'C' THEN 2.0 WHEN 'D' THEN 1.0 
                         WHEN 'F' THEN 0.0 END)) > 0.5;
                         
-- =========================================================
-- Phase 0.2 Query 3: Waiting for Grades
-- Shows: students who have at least one enrollment without 
--        a score, along with the number of ungraded courses.
-- Uses EXISTS (no joins) as required.
-- =========================================================

SELECT s.student_id, 
       s.first_name, 
       s.last_name,
       (SELECT COUNT(*) 
          FROM enrollments e 
         WHERE e.student_id = s.student_id 
           AND e.score IS NULL) AS ungraded_count
FROM students s
WHERE EXISTS (SELECT 1 
                FROM enrollments e 
               WHERE e.student_id = s.student_id 
                 AND e.score IS NULL);    
            
            