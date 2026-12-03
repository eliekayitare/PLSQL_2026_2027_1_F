-- ==============================================================================
 -- FILE    : 01_setup_and_baseline.sql
 --PHASE   : Phase 0 - Setup and SQL Baseline
 --AUTHOR  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================

SET SERVEROUTPUT ON;

-- -----------------------------------------------------------------------------
-- 0.1 Create ENROLLMENT_AUDIT table and ENROLLMENT_AUDIT_SEQ sequence
-- -----------------------------------------------------------------------------
CREATE TABLE enrollment_audit (
    audit_id      NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
    enrollment_id NUMBER        NOT NULL,
    student_id    NUMBER        NOT NULL,
    course_id     NUMBER        NOT NULL,
    action        CHAR(1)       NOT NULL
                                CONSTRAINT chk_enr_audit_action
                                CHECK (action IN ('I', 'U', 'D')),
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     VARCHAR2(5),
    new_grade     VARCHAR2(5),
    changed_by    VARCHAR2(30)  DEFAULT USER NOT NULL,
    changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE SEQUENCE enrollment_audit_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

-- -----------------------------------------------------------------------------
-- 0.2 SQL Baseline Queries (Run before any triggers exist)
-- -----------------------------------------------------------------------------

-- Query 1: Grade mismatches against Rule R5
PROMPT === BASELINE 1: GRADE MISMATCHES ===
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
           WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
           WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
           WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c  ON e.course_id  = c.course_id
WHERE e.score IS NOT NULL
  AND (
      e.grade IS NULL
      OR e.grade <> CASE
          WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
          WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
          WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
          WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
          ELSE 'F'
      END
  )
ORDER BY e.enrollment_id;

-- Query 2: Capacity check (Courses exceeding max_students)
PROMPT === BASELINE 2: CAPACITY CHECK ===
SELECT c.course_id,
       c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

-- Query 3: Student formatting check (email lowercase, names INITCAP)
PROMPT === BASELINE 3: STUDENT FORMATTING CHECK ===
SELECT student_id,
       first_name,
       last_name,
       email,
       status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name))
ORDER BY student_id;