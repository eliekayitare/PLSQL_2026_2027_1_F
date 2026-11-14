-- ============================================================
-- SCRIPT : 05_registration_day_test.sql (Phase 4)
-- Purpose: Registration day integration test and rollback
-- Author : Shania Nyakare | ID: 29700
-- ============================================================

SET SERVEROUTPUT ON

DECLARE
    v_msg VARCHAR2(200);
    v_enr enrollments.enrollment_id%TYPE;
    v_old students.gpa%TYPE;
    v_new students.gpa%TYPE;
BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;

    FOR r IN (
        SELECT 1010 AS sid, 103 AS cid FROM DUAL UNION ALL
        SELECT 1001, 101 FROM DUAL UNION ALL
        SELECT 1016, 110 FROM DUAL UNION ALL
        SELECT 1049, 104 FROM DUAL UNION ALL
        SELECT 1020, 115 FROM DUAL UNION ALL
        SELECT 9999, 101 FROM DUAL UNION ALL
        SELECT 1030, 999 FROM DUAL
    ) LOOP
        pr_enroll_student(r.sid, r.cid, v_msg);
        DBMS_OUTPUT.PUT_LINE(r.sid || '/' || r.cid || ' -> ' || v_msg);
    END LOOP;

    SELECT enrollment_id INTO v_enr FROM enrollments WHERE student_id = 1010 AND course_id = 103;

    pr_record_score(v_enr, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('T8: ' || v_msg);
    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('T9: ' || v_msg);
    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);
    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);

    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('T12: 1001 ' || v_old || ' -> ' || v_new);
    pr_recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('T13: 1010 ' || v_old || ' -> ' || v_new);

    pr_course_report('Computer Science');
END;
/

SELECT action, COUNT(*) AS rows_logged FROM registrar_log GROUP BY action ORDER BY action;

SELECT object_name, object_type, status FROM user_objects 
WHERE object_type IN ('FUNCTION', 'PROCEDURE') ORDER BY object_type, object_name;

ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;