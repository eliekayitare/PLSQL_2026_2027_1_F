-- ============================================================
-- ASSIGNMENT 5
-- PHASE 0: SETUP AND SQL BASELINE
-- Prepared and reviewed by: Mugisha Uwase Talia
-- Student ID: 29211
-- Note: Adapted from a shared reference; verify and test in your
--       own Oracle schema before submission.
-- ============================================================

SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- 0.1 Create REGISTRAR_LOG only when it does not already exist
-- ------------------------------------------------------------

DECLARE
    v_table_count NUMBER;
BEGIN
    SELECT COUNT(*)
      INTO v_table_count
      FROM user_tables
     WHERE table_name = 'REGISTRAR_LOG';

    IF v_table_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE REGISTRAR_LOG (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL,
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(128) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE,
                CONSTRAINT chk_registrar_log_action
                    CHECK (action IN (
                        'ENROLL',
                        'ENROLL_REJECTED',
                        'SCORE',
                        'SCORE_REJECTED',
                        'GPA_UPDATE'
                    ))
            )
        ]';

        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created successfully.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists; no table was created.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- 0.2 Create REGISTRAR_LOG_SEQ only when it does not exist
-- ------------------------------------------------------------

DECLARE
    v_sequence_count NUMBER;
BEGIN
    SELECT COUNT(*)
      INTO v_sequence_count
      FROM user_sequences
     WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_sequence_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE REGISTRAR_LOG_SEQ
                 START WITH 1
                 INCREMENT BY 1
                 NOCACHE';

        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created successfully.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists; no sequence was created.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- 0.3 Tuition baseline for students 1001 through 1010
-- Tuition = active course credits * 150,000 RWF per credit
-- ------------------------------------------------------------

SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.enrollment_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition_rwf
FROM students s
LEFT JOIN enrollments e
       ON e.student_id = s.student_id
      AND UPPER(TRIM(e.status)) = 'ACTIVE'
LEFT JOIN courses c
       ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
ORDER BY
    s.student_id;

-- ------------------------------------------------------------
-- 0.4 Grade distribution baseline for Computer Science courses
-- The score boundaries below follow the baseline in this script.
-- ------------------------------------------------------------

SELECT
    c.course_code,
    SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS grade_a,
    SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS grade_b,
    SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS grade_c,
    SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS grade_d,
    SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS grade_f,
    SUM(
        CASE
            WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL THEN 1
            ELSE 0
        END
    ) AS ungraded
FROM courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id
WHERE UPPER(TRIM(c.department)) = 'COMPUTER SCIENCE'
GROUP BY
    c.course_code
ORDER BY
    c.course_code;

-- ------------------------------------------------------------
-- 0.5 List existing standalone functions and procedures
-- ------------------------------------------------------------

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY
    object_type,
    object_name;
