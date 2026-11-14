SET SERVEROUTPUT ON;

-- ===========================================
-- SETUP: REGISTRAR_LOG table and sequence
-- Purpose : audit trail for the Registrar Module
--           (enrollments, rejections, score changes, GPA changes)
-- Rules   : R8
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE TABLE registrar_log (
    log_id     NUMBER PRIMARY KEY,
    action     VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30) DEFAULT USER,
    logged_at  DATE DEFAULT SYSDATE,
    CONSTRAINT chk_log_action CHECK (action IN
        ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- ===========================================
-- BASELINE QUERY 1: Capacity overview
-- Purpose : seats and fill rate for every course (Active enrollments only)
-- Rules   : R3
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                  AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id) AS seats_left,
       ROUND(COUNT(e.enrollment_id) / NULLIF(c.max_students, 0) * 100, 1) AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id
      AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC;

-- ===========================================
-- BASELINE QUERY 2: GPA check
-- Purpose : students whose stored GPA differs by more than 0.5
--           from the GPA that rule R7 would give them
-- Rules   : R7
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
SELECT s.student_id,
       s.first_name || ' ' || s.last_name    AS student_name,
       s.gpa                                 AS stored_gpa,
       LEAST(ROUND(AVG(e.score) / 25, 2), 4) AS calculated_gpa
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(ROUND(AVG(e.score) / 25, 2), 4)) > 0.5;

-- ===========================================
-- BASELINE QUERY 3: Waiting for grades
-- Purpose : students with at least one enrollment without a score,
--           with the number of ungraded courses (EXISTS + subquery, no join)
-- Rules   : none (SQL recap)
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
          FROM enrollments e2
         WHERE e2.student_id = s.student_id
           AND e2.score IS NULL)           AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1
                FROM enrollments e
               WHERE e.student_id = s.student_id
                 AND e.score IS NULL)
ORDER BY s.student_id;