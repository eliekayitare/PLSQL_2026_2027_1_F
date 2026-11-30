-- ============================================================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- PURPOSE : Phase 0 - Create ENROLLMENT_AUDIT Table & Sequence, and Run
--           Pre-Trigger SQL Data Quality Baseline Queries
-- MODULE  : Registrar Module 2.0 - Triggers
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

SET SERVEROUTPUT ON;

-- ----------------------------------------------------------------------------
-- TASK 0.1: Create ENROLLMENT_AUDIT_SEQ and ENROLLMENT_AUDIT (Idempotent)
-- ----------------------------------------------------------------------------
DECLARE
    v_seq_count NUMBER;
    v_tbl_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_seq_count
    FROM user_sequences
    WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    IF v_seq_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ already exists.');
    END IF;

    SELECT COUNT(*) INTO v_tbl_count
    FROM user_tables
    WHERE table_name = 'ENROLLMENT_AUDIT';

    IF v_tbl_count = 0 THEN
        EXECUTE IMMEDIATE '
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
                old_grade     VARCHAR2(2),
                new_grade     VARCHAR2(2),
                changed_by    VARCHAR2(30) DEFAULT USER,
                changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP,
                CONSTRAINT chk_enr_audit_action CHECK (action IN (''I'', ''U'', ''D''))
            )';
        DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT already exists.');
    END IF;
END;
/

-- ----------------------------------------------------------------------------
-- TASK 0.2: SQL Baseline Queries (Run before any triggers exist)
-- ----------------------------------------------------------------------------

-- Query 1: Grade Mismatches (Rule R5)
-- Finds graded enrollments whose stored grade disagrees with the score-derived grade.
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
        ELSE 'F'
    END AS correct_grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c  ON e.course_id  = c.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, 'NONE') <> CASE 
                                  WHEN e.score >= 90 THEN 'A'
                                  WHEN e.score >= 80 THEN 'B'
                                  WHEN e.score >= 70 THEN 'C'
                                  WHEN e.score >= 60 THEN 'D'
                                  ELSE 'F'
                              END
ORDER BY e.enrollment_id;

-- Query 2: Capacity Check (Rule R4)
-- Finds courses where Active enrollments exceed max_students (0 rows is valid).
SELECT 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e 
    ON c.course_id = e.course_id
   AND e.status = 'Active'
GROUP BY 
    c.course_id, 
    c.course_code, 
    c.course_name, 
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

-- Query 3: Formatting Check (Rule R1)
-- Finds students whose email is not lowercase or whose first/last name is not proper case.
SELECT 
    student_id,
    first_name,
    last_name,
    email,
    status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name  <> INITCAP(TRIM(last_name))
ORDER BY student_id;