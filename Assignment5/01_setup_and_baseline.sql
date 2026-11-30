-- ============================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 0: SETUP AND SQL BASELINE
-- Course: INSY 8311 - Database Development with PL/SQL
-- Author: Umuhire Sangwa Thania
-- ID: 29314
-- ============================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

-- ============================================================
-- 0.1 CHECK AND CREATE REGISTRAR_LOG IF MISSING
-- ============================================================

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM USER_TABLES
    WHERE TABLE_NAME = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE REGISTRAR_LOG (
                LOG_ID NUMBER PRIMARY KEY,
                ACTION VARCHAR2(30) NOT NULL,
                STUDENT_ID NUMBER,
                COURSE_ID NUMBER,
                DETAILS VARCHAR2(400),
                LOGGED_BY VARCHAR2(30) DEFAULT USER,
                LOGGED_AT DATE DEFAULT SYSDATE,
                CONSTRAINT chk_registrar_action CHECK (
                    ACTION IN (
                        ''ENROLL'',
                        ''ENROLL_REJECTED'',
                        ''SCORE'',
                        ''SCORE_REJECTED'',
                        ''GPA_UPDATE''
                    )
                )
            )';

        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists.');
    END IF;
END;
/

-- ============================================================
-- CHECK AND CREATE REGISTRAR_LOG_SEQ IF MISSING
-- ============================================================

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM USER_SEQUENCES
    WHERE SEQUENCE_NAME = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE SEQUENCE REGISTRAR_LOG_SEQ
            START WITH 1
            INCREMENT BY 1
            NOCACHE';

        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists.');
    END IF;
END;
/

-- ============================================================
-- 0.2 SQL BASELINE QUERIES
-- ============================================================

-- ------------------------------------------------------------
-- QUERY 1: TUITION BASELINE
-- Students 1001 to 1010
-- Count Active enrollments and calculate total tuition.
-- Students without enrollments must show zero.
-- ------------------------------------------------------------

COLUMN FULL_NAME FORMAT A30
COLUMN TOTAL_CREDITS FORMAT 999
COLUMN TUITION FORMAT 999,999,999

SELECT
    s.STUDENT_ID,
    s.FIRST_NAME || ' ' || s.LAST_NAME AS FULL_NAME,
    COUNT(e.ENROLLMENT_ID) AS ACTIVE_ENROLLMENTS,
    NVL(SUM(c.CREDITS), 0) AS TOTAL_CREDITS,
    NVL(SUM(c.CREDITS), 0) * 150000 AS TUITION
FROM STUDENTS s
LEFT JOIN ENROLLMENTS e
    ON s.STUDENT_ID = e.STUDENT_ID
    AND e.STATUS = 'Active'
LEFT JOIN COURSES c
    ON e.COURSE_ID = c.COURSE_ID
WHERE s.STUDENT_ID BETWEEN 1001 AND 1010
GROUP BY
    s.STUDENT_ID,
    s.FIRST_NAME,
    s.LAST_NAME
ORDER BY s.STUDENT_ID;

-- ------------------------------------------------------------
-- QUERY 2: COMPUTER SCIENCE GRADE DISTRIBUTION
-- Calculate grades from SCORE using CASE.
-- Do not use the stored GRADE column.
-- ------------------------------------------------------------

COLUMN COURSE_CODE FORMAT A12

SELECT
    c.COURSE_CODE,

    SUM(CASE
        WHEN e.SCORE >= 90 THEN 1 ELSE 0
    END) AS GRADE_A,

    SUM(CASE
        WHEN e.SCORE >= 80 AND e.SCORE < 90
        THEN 1 ELSE 0
    END) AS GRADE_B,

    SUM(CASE
        WHEN e.SCORE >= 70 AND e.SCORE < 80
        THEN 1 ELSE 0
    END) AS GRADE_C,

    SUM(CASE
        WHEN e.SCORE >= 60 AND e.SCORE < 70
        THEN 1 ELSE 0
    END) AS GRADE_D,

    SUM(CASE
        WHEN e.SCORE < 60
        THEN 1 ELSE 0
    END) AS GRADE_F,

    SUM(CASE
        WHEN e.SCORE IS NULL
        THEN 1 ELSE 0
    END) AS UNGRADED

FROM COURSES c
LEFT JOIN ENROLLMENTS e
    ON c.COURSE_ID = e.COURSE_ID
WHERE c.DEPARTMENT = 'Computer Science'
GROUP BY c.COURSE_ID, c.COURSE_CODE
ORDER BY c.COURSE_CODE;

-- ------------------------------------------------------------
-- QUERY 3: CURRENT STANDALONE FUNCTIONS AND PROCEDURES
-- These objects will be replaced by packages.
-- ------------------------------------------------------------

COLUMN OBJECT_NAME FORMAT A35
COLUMN OBJECT_TYPE FORMAT A20
COLUMN STATUS FORMAT A12

SELECT
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM USER_OBJECTS
WHERE OBJECT_TYPE IN ('FUNCTION', 'PROCEDURE')
ORDER BY OBJECT_TYPE, OBJECT_NAME;

-- ============================================================
-- END OF PHASE 0
-- ============================================================