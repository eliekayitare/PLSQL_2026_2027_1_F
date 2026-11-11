-- =========================================================
-- Assignment 4: Registrar Module
-- Script  : 01_setup_and_baseline.sql (Phase 0)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- =========================================================

-- ---------------------------------------------------------
-- 0.1 The log table and its sequence
-- ---------------------------------------------------------
CREATE TABLE registrar_log (
    log_id     NUMBER         CONSTRAINT pk_registrar_log PRIMARY KEY,
    action     VARCHAR2(30)   NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30)   DEFAULT USER,
    logged_at  DATE           DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_log_action CHECK (
        action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                   'SCORE_REJECTED', 'GPA_UPDATE')
    )
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- ---------------------------------------------------------
-- 0.2 SQL baseline
-- Query A: Capacity overview (courses with no enrollments included)
-- ---------------------------------------------------------
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                              AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)             AS seats_left,
       ROUND(COUNT(e.enrollment_id) / NULLIF(c.max_students, 0) * 100, 1) AS fill_rate_pct
FROM   courses c
       LEFT JOIN enrollments e
              ON  e.course_id = c.course_id
              AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC NULLS LAST, c.course_code;

-- ---------------------------------------------------------
-- Query B: GPA check
-- Students whose stored GPA differs by more than 0.5 from the
-- GPA rule R7 would give (avg graded score / 25, 2 decimals, max 4.00)
-- ---------------------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa                              AS stored_gpa,
       r7.calculated_gpa,
       ABS(s.gpa - r7.calculated_gpa)     AS difference
FROM   students s
       JOIN (SELECT student_id,
                    LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS calculated_gpa
             FROM   enrollments
             WHERE  score IS NOT NULL
             GROUP  BY student_id) r7
         ON r7.student_id = s.student_id
WHERE  ABS(s.gpa - r7.calculated_gpa) > 0.5
ORDER  BY difference DESC;

-- ---------------------------------------------------------
-- Query C: Waiting for grades
-- Students with at least one enrollment without a score,
-- plus the number of ungraded courses (EXISTS + subquery, no join)
-- ---------------------------------------------------------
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
ORDER  BY ungraded_courses DESC, s.student_id;

