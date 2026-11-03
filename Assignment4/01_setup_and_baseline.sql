-- INSY 8311 Database Development with PL/SQL
-- Assignment 4 (Project): The AUCA Registrar Module
-- Phase 0: Setup and SQL Baseline
-- Lorie Altessa UGANJE - 28820

SET SERVEROUTPUT ON;

--------------------------------------PHASE 0.1: THE LOG TABLE-------------------------------------------
-----------Clean start---------------------------
-- Drop REGISTRAR_LOG and its sequence only if they already exist.
-- The loops over user_tables / user_sequences run zero times on a fresh
-- database, so the script runs without error the first time and every
-- time after that.
BEGIN
  FOR r IN (SELECT table_name FROM user_tables WHERE table_name = 'REGISTRAR_LOG') LOOP
    EXECUTE IMMEDIATE 'DROP TABLE registrar_log PURGE';
  END LOOP;

  FOR r IN (SELECT sequence_name FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ') LOOP
    EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
  END LOOP;
END;
/

-----------REGISTRAR_LOG---------------------------
-- One row per enrollment, rejected enrollment, score change or GPA
-- change (R8). logged_by and logged_at default to USER and SYSDATE, and
-- the CHECK constraint only accepts the five allowed action names.
CREATE TABLE registrar_log (
  log_id NUMBER CONSTRAINT registrar_log_pk PRIMARY KEY,
  action VARCHAR2(30) NOT NULL,
  student_id NUMBER,
  course_id NUMBER,
  details VARCHAR2(400),
  logged_by VARCHAR2(30) DEFAULT USER,
  logged_at DATE DEFAULT SYSDATE,
  CONSTRAINT registrar_log_action_ck
    CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

-----------REGISTRAR_LOG_SEQ---------------------------
-- Gives each log row its log_id, starting at 1.
CREATE SEQUENCE registrar_log_seq
  START WITH 1
  INCREMENT BY 1
  NOCACHE;

--------------------------------------PHASE 0.2: SQL BASELINE--------------------------------------------
-----------Capacity overview---------------------------
-- Course capacity, Active enrollments, seats left and fill rate.
-- The 'Active' filter is in the ON clause (not WHERE) so the LEFT JOIN
-- still keeps courses with no Active enrollment; COUNT(e.enrollment_id)
-- gives 0 for them. NULLIF avoids dividing by zero if max_students = 0.
SELECT c.course_code,
  c.course_name,
  c.max_students,
  COUNT(e.enrollment_id) AS active_enrollments,
  c.max_students - COUNT(e.enrollment_id) AS seats_left,
  ROUND(COUNT(e.enrollment_id) * 100 / NULLIF(c.max_students, 0), 1) AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
  AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC NULLS LAST, c.course_code;

-----------GPA check---------------------------
-- Students whose stored GPA is more than 0.5 away from the R7 GPA.
-- The inline view applies R7 (average graded score / 25, 2 decimals,
-- never above 4.00). Students with no graded course are not in the view,
-- because R7 does not give them a GPA.
SELECT s.student_id,
  s.first_name || ' ' || s.last_name AS full_name,
  s.gpa AS stored_gpa,
  g.r7_gpa,
  ROUND(ABS(s.gpa - g.r7_gpa), 2) AS difference
FROM students s
JOIN (
  SELECT student_id, LEAST(ROUND(AVG(score) / 25, 2), 4) AS r7_gpa
  FROM enrollments
  WHERE score IS NOT NULL
  GROUP BY student_id
) g ON g.student_id = s.student_id
WHERE ABS(s.gpa - g.r7_gpa) > 0.5
ORDER BY difference DESC, s.student_id;

-----------Waiting for grades---------------------------
-- Students with at least one enrollment that has no score.
-- EXISTS picks the students and a correlated scalar subquery counts
-- their ungraded courses, so no JOIN is used.
SELECT s.student_id,
  s.first_name || ' ' || s.last_name AS full_name,
  (SELECT COUNT(*)
   FROM enrollments e
   WHERE e.student_id = s.student_id
     AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (
  SELECT 1
  FROM enrollments e
  WHERE e.student_id = s.student_id
    AND e.score IS NULL
)
ORDER BY ungraded_courses DESC, s.student_id;
