-- ============================================================
-- Phase 0: Setup and SQL baseline
-- Author: Ingabire Alicia | ID: 20251SEN126
-- ============================================================
SET SERVEROUTPUT ON
 
--  Log table and sequence (R8)
CREATE TABLE registrar_students (
  log_id     NUMBER PRIMARY KEY,
  action     VARCHAR2(30) NOT NULL,
  student_id NUMBER,
  course_id  NUMBER,
  details    VARCHAR2(400),
  logged_by  VARCHAR2(30) DEFAULT USER,
  logged_at  DATE DEFAULT SYSDATE,
  CONSTRAINT ck_registrar_students_action CHECK
    (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);
 
CREATE SEQUENCE registrar_students_seq START WITH 1;
 
-- Sequence for enrollment IDs (created only if it does not already exist)
DECLARE
  v_exists NUMBER;
  v_start  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_exists
  FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';
  IF v_exists = 0 THEN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_start FROM enrollments;
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_seq START WITH ' || v_start;
  END IF;
END;
/
 
--  (a)  Course capacity report: active enrollments, seats left, and fill rate per course
-- (courses with no active enrollments still appear, with a fill rate of 0)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                              AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)             AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100
             / NULLIF(c.max_students, 0), 1)               AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC NULLS LAST;
 
--  (b) GPA mismatch report: students whose stored GPA differs by more than 0.5
-- from the GPA calculated under rule R7 (average score / 25, capped at 4.0)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa AS stored_gpa,
       LEAST(ROUND(AVG(e.score) / 25, 2), 4)AS r7_gpa
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
                    AND e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(ROUND(AVG(e.score) / 25, 2), 4)) > 0.5
ORDER BY s.student_id;
 
-- (c) Waiting for grades (subquery + EXISTS, no join)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*) FROM enrollments e2
        WHERE e2.student_id = s.student_id
          AND e2.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1 FROM enrollments e
               WHERE e.student_id = s.student_id
                 AND e.score IS NULL)
ORDER BY ungraded_courses DESC, s.student_id;
