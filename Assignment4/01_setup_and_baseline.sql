-- ===========================================
-- Purpose : creates REGISTRAR_LOG and REGISTRAR_LOG_SEQ, then runs
--           three baseline SQL queries (capacity, GPA check,
--           waiting for grades)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
 
-- -------------------------------------------
-- 0.1 The log table and its sequence (R8)
-- -------------------------------------------
CREATE TABLE registrar_log (
log_id     NUMBER         CONSTRAINT pk_registrar_log PRIMARY KEY,
action     VARCHAR2(30)   NOT NULL,
student_id NUMBER,
course_id  NUMBER,
details    VARCHAR2(400),
logged_by  VARCHAR2(30)   DEFAULT USER,
logged_at  DATE           DEFAULT SYSDATE,
CONSTRAINT ck_registrar_log_action
CHECK (action IN ('ENROLL', 'ENROLL_REJECTED',
'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);
 
CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- -------------------------------------------
-- 0.2 SQL baseline (keep this output for the report)
-- -------------------------------------------
 
-- Query 1: Capacity overview
-- LEFT JOIN with the status filter in the ON clause so that
-- courses with no Active enrollments still appear.
SELECT c.course_code,c.course_name,c.max_students,
COUNT(e.enrollment_id)  AS active_enrollments,
c.max_students - COUNT(e.enrollment_id)  AS seats_left,
ROUND(COUNT(e.enrollment_id) * 100/ c.max_students, 1)  AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e
ON e.course_id = c.course_id
AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC NULLS LAST, c.course_code;


-- Query 2: GPA check
-- Stored GPA vs the GPA rule R7 would give (average of graded
-- scores / 25, rounded to 2 decimals, capped at 4.00).
SELECT s.student_id,s.first_name || ' ' || s.last_name AS student_name,
s.gpa   AS stored_gpa,r7.calc_gpa   AS r7_gpa,
ABS(s.gpa - r7.calc_gpa) AS difference
FROM students s
JOIN (SELECT student_id,
LEAST(ROUND(AVG(score) / 25, 2), 4) AS calc_gpa
FROM enrollments WHERE score IS NOT NULL
GROUP BY student_id) r7 ON r7.student_id = s.student_id
WHERE ABS(s.gpa - r7.calc_gpa) > 0.5
ORDER BY difference DESC;

-- Query 3: Waiting for grades
-- EXISTS to find the students, a correlated scalar subquery
-- for the count (no join).
SELECT s.student_id,s.first_name || ' ' || s.last_name AS student_name,
(SELECT COUNT(*) FROM enrollments e2
WHERE e2.student_id = s.student_id
AND e2.score IS NULL)  AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1 FROM enrollments e
WHERE e.student_id = s.student_id
AND e.score IS NULL)
ORDER BY ungraded_courses DESC, s.student_id;


