-- ============================================================
-- SCRIPT : 01_setup_and_baseline.sql  (Phase 0)
-- Purpose: creates REGISTRAR_LOG + REGISTRAR_LOG_SEQ and runs the
--          three baseline SQL queries (snapshot before the module)
-- Author : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- Run as : lecturer user in XEPDB1
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 220
SET PAGESIZE 100

-- 0.1 The log table ------------------------------------------
CREATE TABLE registrar_log (
  log_id      NUMBER,
  action      VARCHAR2(30)  NOT NULL,
  student_id  NUMBER,
  course_id   NUMBER,
  details     VARCHAR2(400),
  logged_by   VARCHAR2(30)  DEFAULT USER,
  logged_at   DATE          DEFAULT SYSDATE,
  CONSTRAINT pk_registrar_log PRIMARY KEY (log_id),
  CONSTRAINT chk_registrar_log_action CHECK
    (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- 0.2 SQL baseline --------------------------------------------
-- (a) Capacity overview (courses with no enrollments included)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                    AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                   AS seats_left,
       ROUND(COUNT(e.enrollment_id) / c.max_students * 100, 1)   AS fill_rate_pct
FROM   courses c
       LEFT JOIN enrollments e
              ON e.course_id = c.course_id
             AND e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC, c.course_code;

-- (b) GPA check: stored GPA differs by more than 0.5 from the R7 GPA
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa                              AS stored_gpa,
       g.calc_gpa                         AS r7_gpa
FROM   students s
       JOIN (SELECT student_id,
                    LEAST(4.00, ROUND(AVG(score) / 25, 2)) AS calc_gpa
             FROM   enrollments
             WHERE  score IS NOT NULL
             GROUP  BY student_id) g
         ON g.student_id = s.student_id
WHERE  ABS(s.gpa - g.calc_gpa) > 0.5
ORDER  BY s.student_id;

-- (c) Waiting for grades (EXISTS + scalar subquery, no join)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e2
        WHERE  e2.student_id = s.student_id
        AND    e2.score IS NULL)           AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;
