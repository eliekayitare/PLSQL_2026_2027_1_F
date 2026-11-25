SELECT COLUMN_NAME,
       DATA_TYPE,
       DATA_LENGTH,
       DATA_PRECISION,
       DATA_SCALE,
       NULLABLE
FROM USER_TAB_COLUMNS
WHERE TABLE_NAME = 'ENROLLMENTS'
ORDER BY COLUMN_ID;

SELECT TABLE_NAME
FROM USER_TABLES
WHERE TABLE_NAME = 'ENROLLMENT_AUDIT';

SELECT SEQUENCE_NAME
FROM USER_SEQUENCES
WHERE SEQUENCE_NAME = 'ENROLLMENT_AUDIT_SEQ';
-- ===========================================
-- PHASE 0: CREATE ENROLLMENT_AUDIT
-- Purpose: Store changes made to ENROLLMENTS
-- ===========================================

CREATE TABLE ENROLLMENT_AUDIT (
    audit_id       NUMBER PRIMARY KEY,
    enrollment_id  NUMBER,
    student_id     NUMBER,
    course_id      NUMBER,
    action         CHAR(1)
                   CHECK (action IN ('I', 'U', 'D')),
    old_status     VARCHAR2(20),
    new_status     VARCHAR2(20),
    old_score      NUMBER(5,2),
    new_score      NUMBER(5,2),
    old_grade      VARCHAR2(2),
    new_grade      VARCHAR2(2),
    changed_by     VARCHAR2(30) DEFAULT USER,
    changed_at     TIMESTAMP DEFAULT SYSTIMESTAMP
);
-- Create audit ID sequence

CREATE SEQUENCE ENROLLMENT_AUDIT_SEQ
START WITH 1
INCREMENT BY 1
NOCACHE;

SELECT TABLE_NAME
FROM USER_TABLES
WHERE TABLE_NAME = 'ENROLLMENT_AUDIT';

SELECT SEQUENCE_NAME
FROM USER_SEQUENCES
WHERE SEQUENCE_NAME = 'ENROLLMENT_AUDIT_SEQ';

SELECT TABLE_NAME
FROM USER_TABLES
WHERE TABLE_NAME = 'ENROLLMENT_AUDIT';

DESC STUDENTS;

DESC COURSES;
-- ===========================================
-- PHASE 0.2: GRADE MISMATCH CHECK
-- Purpose: Identify incorrect stored grades
-- ===========================================

SELECT
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade AS stored_grade,
    CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        WHEN e.score < 60 THEN 'F'
        ELSE NULL
    END AS correct_grade
FROM enrollments e
JOIN students s
    ON e.student_id = s.student_id
JOIN courses c
    ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND (
      e.grade <>
      CASE
          WHEN e.score >= 90 THEN 'A'
          WHEN e.score >= 80 THEN 'B'
          WHEN e.score >= 70 THEN 'C'
          WHEN e.score >= 60 THEN 'D'
          WHEN e.score < 60 THEN 'F'
          ELSE NULL
      END
      OR e.grade IS NULL
  );
  
  -- ===========================================
-- PHASE 0.2: COURSE CAPACITY CHECK
-- Purpose: Find courses exceeding capacity
-- ===========================================

SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;
-- ===========================================
-- PHASE 0.2: STUDENT FORMATTING CHECK
-- Purpose: Find incorrectly formatted records
-- ===========================================

SELECT
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name);