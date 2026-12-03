-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 0: SETUP AND SQL BASELINE
-- Run as the lecturer/schema owner. This script preserves existing log objects.

SET SERVEROUTPUT ON;
SET DEFINE OFF;

-- 0.1 Create REGISTRAR_LOG only when it does not already exist.
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM USER_TABLES
    WHERE TABLE_NAME = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE REGISTRAR_LOG (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL
                           CHECK (action IN ('ENROLL','ENROLL_REJECTED','SCORE',
                                             'SCORE_REJECTED','GPA_UPDATE')),
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(30) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE
            )
        ]';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists; preserved.');
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM USER_SEQUENCES
    WHERE SEQUENCE_NAME = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE REGISTRAR_LOG_SEQ START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists; preserved.');
    END IF;
END;
/

-- 0.1 Create ENROLLMENT_AUDIT with source-column datatypes copied from ENROLLMENTS.
-- CTAS preserves the datatype of enrollment_id, student_id, course_id, status,
-- score and grade from the actual ENROLLMENTS table.
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM USER_TABLES
    WHERE TABLE_NAME = 'ENROLLMENT_AUDIT';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE ENROLLMENT_AUDIT AS
            SELECT enrollment_id, student_id, course_id,
                   CAST(NULL AS CHAR(1)) AS action,
                   status AS old_status,
                   status AS new_status,
                   score AS old_score,
                   score AS new_score,
                   grade AS old_grade,
                   grade AS new_grade,
                   CAST(USER AS VARCHAR2(30)) AS changed_by,
                   CAST(SYSTIMESTAMP AS TIMESTAMP) AS changed_at
            FROM ENROLLMENTS
            WHERE 1 = 0
        ]';
        EXECUTE IMMEDIATE 'ALTER TABLE ENROLLMENT_AUDIT ADD (audit_id NUMBER)';
        EXECUTE IMMEDIATE 'ALTER TABLE ENROLLMENT_AUDIT MODIFY (changed_by DEFAULT USER)';
        EXECUTE IMMEDIATE 'ALTER TABLE ENROLLMENT_AUDIT MODIFY (changed_at DEFAULT SYSTIMESTAMP)';
        EXECUTE IMMEDIATE 'ALTER TABLE ENROLLMENT_AUDIT ADD CONSTRAINT PK_ENROLLMENT_AUDIT PRIMARY KEY (audit_id)';
        EXECUTE IMMEDIATE q'[
            ALTER TABLE ENROLLMENT_AUDIT ADD CONSTRAINT CK_ENROLLMENT_AUDIT_ACTION
            CHECK (action IN ('I','U','D'))
        ]';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists; preserved.');
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM USER_SEQUENCES
    WHERE SEQUENCE_NAME = 'ENROLLMENT_AUDIT_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE ENROLLMENT_AUDIT_SEQ START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists; preserved.');
    END IF;
END;
/

-- 0.2 SQL BASELINE: retain the output of each query for comparison at the end.

PROMPT ===== BASELINE 1: GRADE MISMATCHES (R5/R6) =====
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score IS NULL THEN NULL
           WHEN e.score >= 90 THEN 'A'
           WHEN e.score >= 80 THEN 'B'
           WHEN e.score >= 70 THEN 'C'
           WHEN e.score >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM ENROLLMENTS e
JOIN STUDENTS s ON s.student_id = e.student_id
JOIN COURSES c ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '#') <>
      NVL(CASE
              WHEN e.score >= 90 THEN 'A'
              WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C'
              WHEN e.score >= 60 THEN 'D'
              ELSE 'F'
          END, '#')
ORDER BY e.enrollment_id;

PROMPT ===== BASELINE 2: COURSES OVER CAPACITY =====
SELECT c.course_id, c.course_code, c.course_name,
       c.max_students, COUNT(*) AS active_enrollments
FROM COURSES c
JOIN ENROLLMENTS e ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;
-- If this query returns no rows, the baseline capacity check is clean:
-- no course currently has more Active enrollments than its capacity.

PROMPT ===== BASELINE 3: STUDENT FORMATTING ISSUES =====
SELECT student_id, first_name, last_name, email
FROM STUDENTS
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name)
ORDER BY student_id;

PROMPT ===== PHASE 0 COMPLETE =====
