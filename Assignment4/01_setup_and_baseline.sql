-- ============================================================
-- 01_setup_and_baseline.sql   (Phase 0: Setup and SQL baseline)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- Author  : MUNEZERO SANDRA | ID: 28759
-- ============================================================
SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- 0.1  THE LOG TABLE
-- Step A: drop old copies so the script can be re-run without errors.
--   -942  = "table or view does not exist"   (ignored on a fresh database)
--   -2289 = "sequence does not exist"        (ignored on a fresh database)
--   any other error is re-raised so we do not hide real problems.
-- ------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE registrar_log PURGE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -2289 THEN RAISE; END IF;
END;
/

-- Step B: create the table.
--   log_id    : primary key, filled from REGISTRAR_LOG_SEQ by pr_log_action
--   action    : NOT NULL and limited by a CHECK constraint to the 5 allowed words
--   logged_by : defaults to the database user running the statement (USER)
--   logged_at : defaults to the current date/time (SYSDATE)
CREATE TABLE registrar_log (log_id NUMBER CONSTRAINT pk_registrar_log PRIMARY KEY,
action VARCHAR2(30) NOT NULL CONSTRAINT chk_registrar_log_action 
CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')),
student_id NUMBER,
course_id NUMBER,
details VARCHAR2(400),
logged_by VARCHAR2(30) DEFAULT USER,
logged_at DATE DEFAULT SYSDATE
);

-- Step C: the sequence that produces log_id values, starting at 1.
CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- Quick check that both objects exist
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REGISTRAR_LOG', 'REGISTRAR_LOG_SEQ')
ORDER  BY object_name;

-- Sanity check on the lab's own sequence: pr_enroll_student will use ENROLLMENT_SEQ,
-- so its next value must be higher than the largest existing enrollment_id.
SELECT (SELECT MAX(enrollment_id) FROM enrollments) AS max_enrollment_id,
(SELECT last_number FROM user_sequences
WHERE  sequence_name = 'ENROLLMENT_SEQ') AS enrollment_seq_next
FROM   dual;

-- ------------------------------------------------------------
-- 0.2  SQL BASELINE (snapshot of the data BEFORE the module is used)
-- ------------------------------------------------------------
--
-- Query 1: Capacity overview.
-- LEFT JOIN keeps courses with zero enrollments. The Active filter is placed in
-- the ON clause (not in WHERE): in WHERE it would remove the courses that have
-- no Active rows and silently turn the LEFT JOIN into an INNER JOIN.
-- NULLIF avoids a divide-by-zero if a course had max_students = 0.
SELECT c.course_code, c.course_name, c.max_students,
COUNT(e.enrollment_id) AS active_enrollments,c.max_students - COUNT(e.enrollment_id)
AS seats_left, ROUND(COUNT(e.enrollment_id)/ NULLIF(c.max_students, 0) * 100, 1)
AS fill_rate_pct FROM   courses c
LEFT JOIN enrollments e ON  e.course_id = c.course_id
AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC, c.course_code;
--
-- Query 2: GPA check.
-- The inline view works out the R7 GPA (average of graded scores / 25, max 4.00).
-- The average is rounded to 2 decimals first, exactly as fn_student_average will do,
-- so this baseline and the module use the same formula.
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name,
s.gpa AS stored_gpa, calc.calculated_gpa, ABS(s.gpa - calc.calculated_gpa) AS difference
FROM students s JOIN  (SELECT student_id, LEAST(ROUND(ROUND(AVG(score), 2) / 25, 2), 4) AS calculated_gpa
FROM   enrollments
WHERE  score IS NOT NULL
GROUP  BY student_id) calc
ON calc.student_id = s.student_id
WHERE  ABS(s.gpa - calc.calculated_gpa) > 0.5
ORDER  BY difference DESC, s.student_id;
--
-- Query 3: Waiting for grades.
-- EXISTS (in WHERE) finds students with at least one enrollment without a score;
-- a scalar subquery (in SELECT) counts how many. No join is used, as required.
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e2
        WHERE  e2.student_id = s.student_id
        AND    e2.score IS NULL)                 AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;