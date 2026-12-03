SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PHASE 0 | Task 0.1: ENROLLMENT_AUDIT table and ENROLLMENT_AUDIT_SEQ (created only when missing)
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
DECLARE
v_count NUMBER;
BEGIN
SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
IF v_count = 0 THEN
-- CREATE TABLE ... AS SELECT copies the data types of the ENROLLMENTS columns (no rows are copied)
EXECUTE IMMEDIATE 'CREATE TABLE enrollment_audit AS '
|| 'SELECT enrollment_id, student_id, course_id, '
|| 'status AS old_status, status AS new_status, '
|| 'score  AS old_score,  score  AS new_score, '
|| 'grade  AS old_grade,  grade  AS new_grade '
|| 'FROM enrollments WHERE 1 = 0';
EXECUTE IMMEDIATE 'ALTER TABLE enrollment_audit ADD (audit_id NUMBER, action CHAR(1), '
|| 'changed_by VARCHAR2(30) DEFAULT USER, changed_at TIMESTAMP DEFAULT SYSTIMESTAMP)';
EXECUTE IMMEDIATE 'ALTER TABLE enrollment_audit ADD CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id)';
EXECUTE IMMEDIATE 'ALTER TABLE enrollment_audit ADD CONSTRAINT ck_enrollment_audit_action '
|| 'CHECK (action IN (''I'', ''U'', ''D''))';
-- old_ and new_ columns must accept NULL (an INSERT has no old values, a DELETE has no new values)
FOR c IN (SELECT column_name FROM   user_tab_columns
WHERE  table_name = 'ENROLLMENT_AUDIT'
 AND  nullable = 'N'
AND  (column_name LIKE 'OLD\_%' ESCAPE '\' OR column_name LIKE 'NEW\_%' ESCAPE '\'))
LOOP
EXECUTE IMMEDIATE 'ALTER TABLE enrollment_audit MODIFY (' || c.column_name || ' NULL)';
END LOOP;
END IF;

SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
IF v_count = 0 THEN
EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
END IF;
END;
/

-- ===========================================
-- PHASE 0 | Task 0.2 (a): Grade mismatches (stored grade differs from the grade rule R5 gives for the score)
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
SELECT * FROM (SELECT e.enrollment_id,
s.first_name || ' ' || s.last_name AS student_name,
c.course_code,   e.score, e.grade AS stored_grade,
CASE WHEN e.score >= 90 THEN 'A'
    WHEN e.score >= 80 THEN 'B'
    WHEN e.score >= 70 THEN 'C'
    WHEN e.score >= 60 THEN 'D'
    ELSE 'F' END AS correct_grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    JOIN   courses  c ON c.course_id  = e.course_id
    WHERE  e.score IS NOT NULL)
WHERE NVL(stored_grade, '?') <> correct_grade
ORDER BY enrollment_id;

-- ===========================================
-- PHASE 0 | Task 0.2 (b): Capacity check (an empty result is a valid answer: no course is over capacity)
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_enrollments
FROM  courses c
JOIN  enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER  BY c.course_code;

-- ===========================================
-- PHASE 0 | Task 0.2 (c): Formatting check (e-mail not lower case, or names not in proper case)
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
SELECT student_id, first_name, last_name, email,
INITCAP(first_name) AS correct_first_name,
INITCAP(last_name)  AS correct_last_name,
LOWER(email)        AS correct_email
FROM   students
WHERE  email <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER  BY student_id;