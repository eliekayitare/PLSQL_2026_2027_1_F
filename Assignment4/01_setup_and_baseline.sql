SET SERVEROUTPUT ON

--Phase 0 Question 1.
-- creation of table and the unique incriment for the id 
-- the constraints on the actions to take on this table.
CREATE TABLE REGISTRAR_LOG (
    log_id     NUMBER PRIMARY KEY,
    action     VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30) DEFAULT USER,
    logged_at  DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_action CHECK (
        action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
    )
);
CREATE SEQUENCE REGISTRAR_LOG_SEQ 
    START WITH 1 
    INCREMENT BY 1;

--Phase 0
--Question 2 
--a) for every course, the course code, course name, max_students, number
--of Active enrollments, seats left and fill rate in percent (1 decimal place). Courses with no
--enrollments must appear. Order by fill rate, highest first.
SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.student_id) AS active_enrollments,
    (c.max_students - COUNT(e.student_id)) AS seats_left,
    ROUND((COUNT(e.student_id) / c.max_students) * 100, 1) AS fill_rate_percent
FROM 
    courses c
LEFT JOIN 
    enrollments e ON c.course_id = e.course_id AND e.status = 'Active'
GROUP BY 
    c.course_code, c.course_name, c.max_students
ORDER BY 
    fill_rate_percent DESC;

--b)students whose stored GPA differs by more than 0.5 from the GPA that rule R7
--would give them, with both values side by side.
SELECT s.student_id,
       s.first_name,
       s.gpa  AS stored_gpa,
       r7.avg_gpa AS r7_gpa,
       ABS(s.gpa - r7.avg_gpa)AS difference
FROM   students s
JOIN  (SELECT e.student_id,
              ROUND(LEAST(AVG(e.score) / 25, 4), 2) AS avg_gpa
       FROM   enrollments e
       GROUP  BY e.student_id
       HAVING COUNT(e.score) >= 1) r7
       ON r7.student_id = s.student_id
WHERE  ABS(s.gpa - r7.avg_gpa) > 0.5
ORDER  BY difference DESC;

--c)students who have at least one enrollment without a score, with the
--number of ungraded courses. Use a subquery or EXISTS, not a join.
SELECT s.student_id,
       s.first_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL)          AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.first_name;


