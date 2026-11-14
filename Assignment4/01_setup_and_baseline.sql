SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 100
SET LINESIZE 200
SET TAB OFF

BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE registrar_log CASCADE CONSTRAINTS';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN
      RAISE;
    END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -2289 THEN
      RAISE;
    END IF;
END;
/

CREATE TABLE registrar_log (
  log_id     NUMBER PRIMARY KEY,
  action     VARCHAR2(30) NOT NULL,
  student_id NUMBER,
  course_id  NUMBER,
  details    VARCHAR2(400),
  logged_by  VARCHAR2(30) DEFAULT USER,
  logged_at  DATE DEFAULT SYSDATE,
  CONSTRAINT registrar_log_action_chk
    CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

COLUMN course_code FORMAT A10
COLUMN course_name FORMAT A32
COLUMN max_students FORMAT 999
COLUMN active_enrollments FORMAT 999
COLUMN seats_left FORMAT 999
COLUMN fill_rate_pct FORMAT 999.9

SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id) AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100 / NULLIF(c.max_students, 0), 1) AS fill_rate_pct
FROM   courses c
LEFT   JOIN enrollments e
       ON e.course_id = c.course_id
      AND e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC NULLS LAST, c.course_code;

CLEAR COLUMNS

COLUMN first_name FORMAT A12
COLUMN last_name FORMAT A12
COLUMN stored_gpa FORMAT 9.99
COLUMN calculated_gpa FORMAT 9.99
COLUMN difference FORMAT 9.99

WITH calculated AS (
  SELECT s.student_id,
         s.first_name,
         s.last_name,
         s.gpa AS stored_gpa,
         ROUND(LEAST(AVG(e.score) / 25, 4), 2) AS calculated_gpa
  FROM   students s
  JOIN   enrollments e ON e.student_id = s.student_id
  WHERE  e.score IS NOT NULL
  GROUP  BY s.student_id, s.first_name, s.last_name, s.gpa
)
SELECT student_id,
       first_name,
       last_name,
       stored_gpa,
       calculated_gpa,
       ROUND(ABS(stored_gpa - calculated_gpa), 2) AS difference
FROM   calculated
WHERE  stored_gpa IS NULL
   OR  ABS(stored_gpa - calculated_gpa) > 0.5
ORDER  BY difference DESC NULLS LAST, student_id;

CLEAR COLUMNS

COLUMN first_name FORMAT A12
COLUMN last_name FORMAT A12
COLUMN ungraded_courses FORMAT 999

SELECT s.student_id,
       s.first_name,
       s.last_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
          AND  e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
                 AND  e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;

CLEAR COLUMNS
