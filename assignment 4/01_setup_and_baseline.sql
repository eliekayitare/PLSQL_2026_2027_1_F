-- ============================================================
-- Project : INSY 8311 - Assignment 4: Registrar Module
-- File    : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL baseline
-- Author  : Shania Nyakare | ID: 29700
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- 0.1 The log table and its sequence (R8)
-- ------------------------------------------------------------
CREATE TABLE registrar_log (
    log_id      NUMBER        PRIMARY KEY,
    action      VARCHAR2(30)    NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30)    DEFAULT USER,
    logged_at   DATE            DEFAULT SYSDATE,
    CONSTRAINT registrar_log_action_ck
        CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- ------------------------------------------------------------
-- 0.2 SQL baseline (snapshot of the current data)
-- ------------------------------------------------------------

-- Query 1: Capacity overview, highest fill rate first.
-- The inner join leaves out courses with no Active enrollments.
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(*)                                     AS active_enrollments,
       c.max_students - COUNT(*)                    AS seats_left,
       ROUND(COUNT(*) / c.max_students * 100, 1)    AS fill_rate_pct
FROM   courses c
       JOIN enrollments e
         ON e.course_id = c.course_id
        AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC, c.course_code;

-- Query 2: GPA check. Stored GPA vs the GPA rule R7 would give,
-- only where the two differ by more than 0.5.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name   AS student_name,
       s.gpa                               AS stored_gpa,
       r7.r7_gpa
FROM   students s
       JOIN (SELECT student_id,
                    LEAST(ROUND(AVG(score) / 25, 2), 4) AS r7_gpa
             FROM   enrollments
             WHERE  score IS NOT NULL
             GROUP  BY student_id) r7
         ON r7.student_id = s.student_id
WHERE  ABS(s.gpa - r7.r7_gpa) > 0.5
ORDER  BY ABS(s.gpa - r7.r7_gpa) DESC, s.student_id;

-- Query 3: Waiting for grades. EXISTS (not a join) finds the students,
-- a scalar subquery counts their ungraded enrollments.
SELECT s.student_id,
       s.first_name,
       s.last_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;