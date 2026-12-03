  Phase 0  Author: Rwigamba Irakoze Corban Id:20251sen254
  - 0.1 Audit table (CONFIRM the old_/new_ types against your ENROLLMENTS columns)
CREATE TABLE enrollment_audit (
    audit_id      NUMBER PRIMARY KEY,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
    action        CHAR(1) NOT NULL,
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     CHAR(1),
    new_grade     CHAR(1),
    changed_by    VARCHAR2(30) DEFAULT USER,
    changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP,
    CONSTRAINT chk_enr_audit_action CHECK (action IN ('I', 'U', 'D'))
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1;

-- 0.2 Query 1: grade mismatches (correct grade calculated with CASE per rule R5)
SELECT enrollment_id, student_name, course_code, score, stored_grade, correct_grade
FROM (
    SELECT e.enrollment_id,
           s.first_name || ' ' || s.last_name AS student_name,
           c.course_code,
           e.score,
           e.grade AS stored_grade,
           CASE WHEN e.score >= 90 THEN 'A'
                WHEN e.score >= 80 THEN 'B'
                WHEN e.score >= 70 THEN 'C'
                WHEN e.score >= 60 THEN 'D'
                ELSE 'F' END AS correct_grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    JOIN   courses  c ON c.course_id  = e.course_id
    WHERE  e.score IS NOT NULL
)
WHERE NVL(stored_grade, '?') <> correct_grade
ORDER BY enrollment_id;

-- 0.2 Query 2: capacity check (an empty result is a valid answer)
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 0.2 Query 3: formatting check (e-mail not lower case, names not in proper case)
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;