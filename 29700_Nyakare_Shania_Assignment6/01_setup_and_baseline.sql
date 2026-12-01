-- ============================================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PHASE : Phase 0 - Setup and SQL Baseline
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- 0.1 Audit table and sequence
-- The data types of the audit columns are read from ENROLLMENTS (USER_TAB_COLUMNS),
-- so they are always the same as in the original table.
-- The script checks USER_TABLES and USER_SEQUENCES first, so it can run twice.
-- ============================================================================
DECLARE
    v_count NUMBER;
    v_sql   VARCHAR2(4000);

    -- col_type: data type of one ENROLLMENTS column, written as text for the DDL
    FUNCTION col_type (p_column IN VARCHAR2) RETURN VARCHAR2 IS
        v_type  user_tab_columns.data_type%TYPE;
        v_len   user_tab_columns.char_length%TYPE;
        v_prec  user_tab_columns.data_precision%TYPE;
        v_scale user_tab_columns.data_scale%TYPE;
    BEGIN
        SELECT data_type, char_length, data_precision, data_scale
          INTO v_type, v_len, v_prec, v_scale
          FROM user_tab_columns
         WHERE table_name  = 'ENROLLMENTS'
           AND column_name = UPPER(p_column);

        RETURN CASE
                   WHEN v_type IN ('VARCHAR2', 'CHAR')
                       THEN v_type || '(' || v_len || ')'
                   WHEN v_type = 'NUMBER' AND v_prec IS NOT NULL
                       THEN 'NUMBER(' || v_prec || ',' || NVL(v_scale, 0) || ')'
                   ELSE v_type
               END;
    END col_type;
BEGIN
    SELECT COUNT(*)
      INTO v_count
      FROM user_tables
     WHERE table_name = 'ENROLLMENT_AUDIT';

    IF v_count = 0 THEN
        v_sql := 'CREATE TABLE enrollment_audit ('
              || 'audit_id NUMBER PRIMARY KEY, '
              || 'enrollment_id ' || col_type('enrollment_id') || ', '
              || 'student_id ' || col_type('student_id') || ', '
              || 'course_id ' || col_type('course_id') || ', '
              || 'action CHAR(1) CHECK (action IN (''I'', ''U'', ''D'')), '
              || 'old_status ' || col_type('status') || ', '
              || 'new_status ' || col_type('status') || ', '
              || 'old_score ' || col_type('score') || ', '
              || 'new_score ' || col_type('score') || ', '
              || 'old_grade ' || col_type('grade') || ', '
              || 'new_grade ' || col_type('grade') || ', '
              || 'changed_by VARCHAR2(30) DEFAULT USER, '
              || 'changed_at TIMESTAMP DEFAULT SYSTIMESTAMP)';
        EXECUTE IMMEDIATE v_sql;
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists, kept as it is.');
    END IF;

    SELECT COUNT(*)
      INTO v_count
      FROM user_sequences
     WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists, kept as it is.');
    END IF;
END;
/

-- ============================================================================
-- 0.2 SQL baseline (run before any trigger exists, run again in script 07)
-- ============================================================================

-- Query 1: Grade mismatches
-- Graded enrollments whose stored grade is not the grade that rule R5 gives.
SELECT
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade                            AS stored_grade,
    CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END                                AS correct_grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE e.score IS NOT NULL
  AND (e.grade IS NULL
       OR e.grade <> CASE
                         WHEN e.score >= 90 THEN 'A'
                         WHEN e.score >= 80 THEN 'B'
                         WHEN e.score >= 70 THEN 'C'
                         WHEN e.score >= 60 THEN 'D'
                         ELSE 'F'
                     END)
ORDER BY e.enrollment_id;

-- Query 2: Capacity check
-- Courses with more Active enrollments than max_students (an empty result is a valid answer).
SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_code;

-- Query 3: Formatting check
-- E-mail not in lower case, or first or last name not in proper case.
SELECT
    student_id,
    first_name,
    last_name,
    email
FROM students
WHERE email      <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name  <> INITCAP(last_name)
ORDER BY student_id;