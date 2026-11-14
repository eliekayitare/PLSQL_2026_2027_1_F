-- ============================================================================
-- File   : 01_setup_and_baseline.sql
-- Phase 0: Registrar Log Table and Sequence 
-- Author : Elissa Tuyumvire  ID: 29736
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0.1 Sequence and Log Table
-- ----------------------------------------------------------------------------
CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

CREATE TABLE registrar_log (
    log_id      NUMBER CONSTRAINT pk_registrar_log PRIMARY KEY,
    action      VARCHAR2(30) CONSTRAINT nn_registrar_log_action NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30)  DEFAULT USER,
    logged_at   DATE          DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_log_action CHECK (
        action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
    )
);



-- ----------------------------------------------------------------------------
-- 0.2 SQL Baseline Queries
-- ----------------------------------------------------------------------------

-- 1. Capacity overview: all courses (including 0 enrollments), ordered by fill rate DESC

SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id) AS seats_left,
       ROUND((COUNT(e.enrollment_id) / NULLIF(c.max_students, 0)) * 100, 1) AS fill_rate_pct
  FROM courses c
  LEFT JOIN enrollments e
    ON c.course_id = e.course_id
   AND e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
 ORDER BY fill_rate_pct DESC, c.course_code;




-- ----------------------------------------------------------------------------
-- 0.2 SQL Baseline Queries
-- ----------------------------------------------------------------------------

 -- 2. GPA check: students whose stored GPA differs by more than 0.5 from Rule R7 GPA
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa AS stored_gpa,
       LEAST(ROUND(AVG(e.score) / 25, 2), 4.00) AS calculated_gpa,
       ROUND(ABS(NVL(s.gpa, 0) - LEAST(ROUND(AVG(e.score) / 25, 2), 4.00)), 2) AS gpa_difference
  FROM students s
  JOIN enrollments e
    ON s.student_id = e.student_id
 WHERE e.score IS NOT NULL
 GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(NVL(s.gpa, 0) - LEAST(ROUND(AVG(e.score) / 25, 2), 4.00)) > 0.5
 ORDER BY gpa_difference DESC, s.student_id;




-- ----------------------------------------------------------------------------
-- 0.2 SQL Baseline Queries
-- ----------------------------------------------------------------------------

 -- 3. Waiting for grades: students with at least one ungraded enrollment (subquery/EXISTS only, no JOIN)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
          FROM enrollments e
         WHERE e.student_id = s.student_id
           AND e.score IS NULL) AS ungraded_courses
  FROM students s
 WHERE EXISTS (SELECT 1
                 FROM enrollments e
                WHERE e.student_id = s.student_id
                  AND e.score IS NULL)
 ORDER BY ungraded_courses DESC, s.student_id;