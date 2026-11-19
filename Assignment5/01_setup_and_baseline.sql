-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - log table setup and SQL baseline
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
SET SERVEROUTPUT ON;



-- -------------------------------------------
-- 0.2a Tuition baseline (students 1001 to 1010)
-- Only Active enrollments count (R10)
-- -------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name   AS full_name,
       COUNT(e.enrollment_id)               AS active_enrollments,
       NVL(SUM(c.credits), 0)               AS total_credits,
       NVL(SUM(c.credits), 0) * 150000      AS tuition
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
                       AND e.status = 'Active'
LEFT JOIN courses c     ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- -------------------------------------------
-- 0.2b Grade distribution for Computer Science courses (R6)
-- -------------------------------------------
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END)                  AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS d_count,
       COUNT(CASE WHEN e.score < 60 THEN 1 END)                   AS f_count,
       COUNT(e.enrollment_id) - COUNT(e.score)                    AS ungraded
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- -------------------------------------------
-- 0.2c Standalone functions/procedures (to be replaced)
-- -------------------------------------------
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;