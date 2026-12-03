SET SERVEROUTPUT ON SIZE UNLIMITED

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
                log_id     NUMBER        CONSTRAINT pk_registrar_log PRIMARY KEY,
                action     VARCHAR2(30)  NOT NULL
                           CONSTRAINT chk_registrar_log_action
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
                logged_by  VARCHAR2(128) DEFAULT USER NOT NULL,
                logged_at  DATE          DEFAULT SYSDATE NOT NULL
            )
        ]';
        DBMS_OUTPUT.PUT_LINE('Created table REGISTRAR_LOG.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists; keeping existing table.');
    END IF;

    SELECT COUNT(*)
      INTO v_seq_cnt
      FROM user_sequences
     WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_seq_cnt = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE SEQUENCE registrar_log_seq
                START WITH 1
                INCREMENT BY 1
                NOCACHE
                NOCYCLE
        ]';
        DBMS_OUTPUT.PUT_LINE('Created sequence REGISTRAR_LOG_SEQ.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists; keeping existing sequence.');
    END IF;
END;
/

SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
       NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits END), 0) AS total_credits,
       NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits END), 0) * 150000 AS tuition_rwf
  FROM students s
  LEFT JOIN enrollments e
         ON e.student_id = s.student_id
  LEFT JOIN courses c
         ON c.course_id = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id, s.first_name, s.last_name
 ORDER BY s.student_id;

SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS grade_a,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
       COUNT(CASE WHEN e.score < 60 THEN 1 END) AS grade_f,
       COUNT(CASE WHEN e.score IS NULL THEN 1 END) AS ungraded
  FROM courses c
  LEFT JOIN enrollments e
         ON e.course_id = c.course_id
 WHERE c.course_code LIKE 'CS%'
    OR UPPER(c.department) LIKE '%COMPUTER SCIENCE%'
 GROUP BY c.course_code, c.course_id
 ORDER BY c.course_code;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;