SET SERVEROUTPUT ON
-- ---------------------------------------------------------------------
-- Drop old copies first so the script can be re-run during development.
-- The exceptions only mean "the object did not exist yet".
-- ---------------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE registrar_log CASCADE CONSTRAINTS';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/

-- The log table (R8). The action column accepts only five values.
CREATE TABLE registrar_log (
  log_id      NUMBER        CONSTRAINT registrar_log_pk PRIMARY KEY,
  action      VARCHAR2(30)  NOT NULL
              CONSTRAINT registrar_log_action_ck
              CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                                'SCORE_REJECTED', 'GPA_UPDATE')),
  student_id  NUMBER,
  course_id   NUMBER,
  details     VARCHAR2(400),
  logged_by   VARCHAR2(30)  DEFAULT USER,
  logged_at   DATE          DEFAULT SYSDATE
);

CREATE SEQUENCE registrar_log_seq START WITH 1;

-- Courses with no Active enrollments still appear (the subquery returns 0).

SELECT x.course_code,
       x.course_name,
       x.max_students,
       x.active_enrollments,
       x.max_students - x.active_enrollments AS seats_left,
       ROUND(100 * x.active_enrollments / NULLIF(x.max_students, 0), 1) AS fill_rate_pct
  FROM (SELECT c.course_id,
               c.course_code,
               c.course_name,
               c.max_students,
               (SELECT COUNT(*)
                  FROM enrollments e
                 WHERE e.course_id = c.course_id
                   AND e.status = 'Active') AS active_enrollments
          FROM courses c) x
 ORDER BY fill_rate_pct DESC NULLS LAST;

-- Only students with at least one graded course are compared.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa                              AS stored_gpa,
       r7.r7_gpa,
       ABS(s.gpa - r7.r7_gpa)             AS difference
  FROM students s
  JOIN (SELECT e.student_id,
               LEAST(ROUND(ROUND(AVG(e.score), 2) / 25, 2), 4) AS r7_gpa
          FROM enrollments e
         WHERE e.score IS NOT NULL
         GROUP BY e.student_id) r7
    ON r7.student_id = s.student_id
 WHERE ABS(s.gpa - r7.r7_gpa) > 0.5
 ORDER BY difference DESC;

-- Uses EXISTS and a subquery, not a join, as the brief requires.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
          FROM enrollments e
         WHERE e.student_id = s.student_id
           AND e.score IS NULL)           AS ungraded_courses
  FROM students s
 WHERE EXISTS (SELECT 1
                 FROM enrollments e
                WHERE e.student_id = s.student_id
                  AND e.score IS NULL)
 ORDER BY ungraded_courses DESC, s.student_id;
