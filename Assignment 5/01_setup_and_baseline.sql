SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 0.1: Ensure REGISTRAR_LOG and REGISTRAR_LOG_SEQ exist
-- ============================================================================
DECLARE
    v_table_cnt NUMBER := 0;
    v_seq_cnt   NUMBER := 0;
BEGIN
    SELECT COUNT(*)
    INTO v_table_cnt
    FROM user_tables
    WHERE table_name = 'REGISTRAR_LOG';

    IF v_table_cnt = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE registrar_log (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL
                           CHECK (action IN (
                               'ENROLL',
                               'ENROLL_REJECTED',
                               'SCORE',
                               'SCORE_REJECTED',
                               'GPA_UPDATE'
                           )),
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(128) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE
            )
        ]';
        DBMS_OUTPUT.PUT_LINE('Created REGISTRAR_LOG table.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists; keeping existing table.');
    END IF;

    SELECT COUNT(*)
    INTO v_seq_cnt
    FROM user_sequences
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_seq_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('Created REGISTRAR_LOG_SEQ sequence.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists; keeping existing sequence.');
    END IF;
END;
/

-- ============================================================================
-- Phase 0.2 (Query 1): Tuition baseline for students 1001 to 1010
-- ============================================================================
SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(CASE WHEN UPPER(e.status) = 'ACTIVE' THEN 1 END) AS active_enrollments,
    NVL(SUM(CASE WHEN UPPER(e.status) = 'ACTIVE' THEN c.credits END), 0) AS total_credits,
    NVL(SUM(CASE WHEN UPPER(e.status) = 'ACTIVE' THEN c.credits END), 0) * 150000 AS tuition_rwf
FROM students s
LEFT JOIN enrollments e
    ON e.student_id = s.student_id
LEFT JOIN courses c
    ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- ============================================================================
-- Phase 0.2 (Query 2): Grade distribution for Computer Science courses (R6)
-- ============================================================================
WITH scored_courses AS (
    SELECT
        c.course_id,
        c.course_code,
        e.score,
        CASE
            WHEN e.score IS NULL THEN 'UNGRADED'
            WHEN e.score >= 90 THEN 'A'
            WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C'
            WHEN e.score >= 60 THEN 'D'
            ELSE 'F'
        END AS derived_grade
    FROM courses c
    LEFT JOIN enrollments e
        ON e.course_id = c.course_id
    WHERE UPPER(c.course_code) LIKE 'CS%'
)
SELECT
    course_code,
    COUNT(CASE WHEN derived_grade = 'A' THEN 1 END) AS grade_a,
    COUNT(CASE WHEN derived_grade = 'B' THEN 1 END) AS grade_b,
    COUNT(CASE WHEN derived_grade = 'C' THEN 1 END) AS grade_c,
    COUNT(CASE WHEN derived_grade = 'D' THEN 1 END) AS grade_d,
    COUNT(CASE WHEN derived_grade = 'F' THEN 1 END) AS grade_f,
    COUNT(CASE WHEN derived_grade = 'UNGRADED' THEN 1 END) AS ungraded_count
FROM scored_courses
GROUP BY course_id, course_code
ORDER BY course_code;

-- ============================================================================
-- Phase 0.2 (Query 3): Existing standalone functions and procedures
-- ============================================================================
SELECT
    object_name,
    object_type,
    status,
    last_ddl_time
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;



