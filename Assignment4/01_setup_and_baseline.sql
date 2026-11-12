-- ============================================================
-- File    : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL baseline
-- Author  : Marvin Sharangabo | ID: 29729
-- Course  : INSY 8311 - Database Development with PL/SQL
-- ============================================================

-- ------------------------------------------------------------
-- 0.1 The log table and its sequence (rule R8)
-- ------------------------------------------------------------
CREATE TABLE registrar_log (
    log_id      NUMBER        PRIMARY KEY,
    action      VARCHAR2(30)  NOT NULL
                CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                                  'SCORE_REJECTED', 'GPA_UPDATE')),
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30)  DEFAULT USER,
    logged_at   DATE          DEFAULT SYSDATE
);

CREATE SEQUENCE registrar_log_seq
    START WITH 1
    INCREMENT BY 1;

-- ------------------------------------------------------------
-- 0.2 SQL baseline: three snapshots of the current data
-- ------------------------------------------------------------

-- Query 1: Capacity overview
-- LEFT JOIN keeps courses that have no enrollments.
-- The status filter is in the ON clause so those courses still appear.
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                               AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)              AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100 / c.max_students, 1) AS fill_rate_pct
FROM   courses c
       LEFT JOIN enrollments e
              ON  e.course_id = c.course_id
              AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC;

-- Query 2: GPA check
-- Rule R7: GPA = average graded score / 25, 2 decimals, never above 4.00.
-- Shows students whose stored GPA is more than 0.5 away from that value.
-- Query 2: GPA check
-- Rule R7: GPA = average graded score / 25, 2 decimals, never above 4.00
SELECT s.student_id,
       s.first_name || ' ' || s.last_name      AS student_name,
       s.gpa                                   AS stored_gpa,
       LEAST(ROUND(AVG(e.score) / 25, 2), 4)   AS r7_gpa
FROM   students s
       JOIN enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL                     -- graded courses only
GROUP  BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(ROUND(AVG(e.score) / 25, 2), 4)) > 0.5
ORDER  BY s.student_id;

-- Query 3: Waiting for grades
-- Uses EXISTS and a scalar subquery, not a join.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL)            AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;
