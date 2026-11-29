-- =====================================================================
-- Assignment 6 - Phase 0 : Setup and SQL baseline
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- =====================================================================
SET SERVEROUTPUT ON;

-- ---------------------------------------------------------------------
-- 0.1 Audit table and sequence
-- ---------------------------------------------------------------------
CREATE SEQUENCE enrollment_audit_seq
  START WITH 1 INCREMENT BY 1 NOCACHE NOCYCLE;

CREATE TABLE enrollment_audit (
  audit_id      NUMBER PRIMARY KEY,
  enrollment_id NUMBER,
  student_id    NUMBER,
  course_id     NUMBER,
  action        CHAR(1) CHECK (action IN ('I', 'U', 'D')),
  old_status    VARCHAR2(20),
  new_status    VARCHAR2(20),
  old_score     NUMBER(5,2),
  new_score     NUMBER(5,2),
  old_grade     VARCHAR2(2),
  new_grade     VARCHAR2(2),
  changed_by    VARCHAR2(30) DEFAULT USER,
  changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP
);

-- ---------------------------------------------------------------------
-- 0.1b Compatible reg_util_pkg from Assignment 5.
-- Recreated here because the original A5 scripts are not supplied.
-- The two functions are the exact interface used by the triggers.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE reg_util_pkg AS
  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(p_score * 2) / 2;
  END round_score;

  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    ELSIF p_score >= 90 THEN
      RETURN 'A';
    ELSIF p_score >= 80 THEN
      RETURN 'B';
    ELSIF p_score >= 70 THEN
      RETURN 'C';
    ELSIF p_score >= 60 THEN
      RETURN 'D';
    ELSE
      RETURN 'F';
    END IF;
  END letter_grade;

END reg_util_pkg;
/

-- ---------------------------------------------------------------------
-- 0.2 Baseline query 1 : Grade mismatches
-- ---------------------------------------------------------------------
SELECT enrollment_id,
       student_name,
       course_code,
       score,
       stored_grade,
       correct_grade
FROM (
  SELECT e.enrollment_id,
         s.first_name || ' ' || s.last_name AS student_name,
         c.course_code,
         e.score,
         e.grade AS stored_grade,
         CASE
           WHEN e.score >= 90 THEN 'A'
           WHEN e.score >= 80 THEN 'B'
           WHEN e.score >= 70 THEN 'C'
           WHEN e.score >= 60 THEN 'D'
           ELSE 'F'
         END AS correct_grade
  FROM enrollments e
  JOIN students s ON s.student_id = e.student_id
  JOIN courses c   ON c.course_id  = e.course_id
  WHERE e.score IS NOT NULL
)
WHERE NVL(stored_grade, '#') <> NVL(correct_grade, '#')
ORDER BY enrollment_id;

-- ---------------------------------------------------------------------
-- 0.2 Baseline query 2 : Capacity check
-- ---------------------------------------------------------------------
SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

-- Empty result is a valid answer. Record the row count in README.md.

-- ---------------------------------------------------------------------
-- 0.2 Baseline query 3 : Formatting check
-- ---------------------------------------------------------------------
SELECT student_id,
       first_name,
       last_name,
       email
FROM students
WHERE NVL(email, '#')      <> NVL(LOWER(email), '#')
   OR NVL(first_name, '#') <> NVL(INITCAP(first_name), '#')
   OR NVL(last_name, '#')  <> NVL(INITCAP(last_name), '#')
ORDER BY student_id;
