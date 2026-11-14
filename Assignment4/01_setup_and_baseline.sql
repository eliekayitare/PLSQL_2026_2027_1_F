-- 01_setup_and_baseline.sql | Phase 0 | Author: Rwigamba Irakoze Corban 
-- ID: 20251SEN254

-- PHASE 0
-- Query 1 Log table and sequence
-- Created registration log  table that will be used in our registrar modlue 
--  with columns that have the following  constraints with a sequence that increases to one 

CREATE TABLE registrar_log (
    log_id     NUMBER PRIMARY KEY,
    action     VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30) DEFAULT USER,
    logged_at  DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_log_action CHECK
        (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

--phase 0
--Query 1  sql baseline recap this query gives an overall report of the capacity overview of the courses
-- by the use of the left join on the enrollments table
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) / c.max_students * 100, 1)  AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC;

-- phase o
-- query 2 
-- students whose stored GPA differs by more than 0.5 from the GPA that rule R7
--would give them, with both values side by side.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa                              AS stored_gpa,
       calc.r7_gpa                        AS calculated_gpa
FROM   students s
JOIN  (SELECT student_id,
              LEAST(ROUND(AVG(score) / 25, 2), 4) AS r7_gpa
       FROM   enrollments
       WHERE  score IS NOT NULL
       GROUP BY student_id) calc
       ON calc.student_id = s.student_id
WHERE  ABS(s.gpa - calc.r7_gpa) > 0.5
ORDER BY s.student_id;
-- Phase 0
 --Query 3: students who have at least one enrollment without a score, with the
--number of ungraded courses. Use a subquery or EXISTS, not a join.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e2
        WHERE  e2.student_id = s.student_id
        AND    e2.score IS NULL)          AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER BY s.student_id;