SET SERVEROUTPUT ON

-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
DECLARE
    v_start  DATE := SYSDATE;
    v_msg    VARCHAR2(200);
    v_enr_id enrollments.enrollment_id%TYPE;
    v_old    students.gpa%TYPE;
    v_new    students.gpa%TYPE;
    v_count  NUMBER;
BEGIN
    -- Step 1: test conditions
    DBMS_OUTPUT.PUT_LINE('--- Step 1: Test conditions ---');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

    -- Step 2: enrollment requests (T1-T7)
    DBMS_OUTPUT.PUT_LINE('--- Step 2: Enrollment requests ---');
    FOR r IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
        SELECT 1001, 101 FROM dual UNION ALL
        SELECT 1016, 110 FROM dual UNION ALL
        SELECT 1049, 104 FROM dual UNION ALL
        SELECT 1020, 115 FROM dual UNION ALL
        SELECT 9999, 101 FROM dual UNION ALL
        SELECT 1030, 999 FROM dual
    ) LOOP
        pr_enroll_student(r.student_id, r.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE(r.student_id || ' / ' || r.course_id || ' -> ' || v_msg);
    END LOOP;

    -- Step 3: scores (T8-T11)
    DBMS_OUTPUT.PUT_LINE('--- Step 3: Scores ---');
    SELECT enrollment_id INTO v_enr_id
    FROM enrollments
    WHERE student_id = 1010 AND course_id = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);  DBMS_OUTPUT.PUT_LINE('T8 : ' || v_msg);
    pr_record_score(3,        91.2, v_msg);  DBMS_OUTPUT.PUT_LINE('T9 : ' || v_msg);
    pr_record_score(5,        105,  v_msg);  DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);
    pr_record_score(9999,     80,   v_msg);  DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);

    -- Step 4: GPA (T12-T13)
    DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA ---');
    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('1001: ' || v_old || ' -> ' || v_new);
    pr_recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('1010: ' || v_old || ' -> ' || v_new);

    -- Step 5: report
    DBMS_OUTPUT.PUT_LINE('--- Step 5: Report ---');
    pr_course_report('Computer Science');

    -- Step 6: verification (T14)
    DBMS_OUTPUT.PUT_LINE('--- Step 6: Verification ---');
    FOR r IN (SELECT action, COUNT(*) AS n
              FROM registrar_log
              WHERE logged_at >= v_start
              GROUP BY action
              ORDER BY action) LOOP
        DBMS_OUTPUT.PUT_LINE('Log ' || r.action || ': ' || r.n);
    END LOOP;

    FOR r IN (SELECT object_name, object_type, status
              FROM user_objects
              WHERE object_type IN ('FUNCTION', 'PROCEDURE')
                AND (object_name LIKE 'FN\_%' ESCAPE '\'
                  OR object_name LIKE 'PR\_%' ESCAPE '\')
              ORDER BY object_type, object_name) LOOP
        DBMS_OUTPUT.PUT_LINE(r.object_type || ' ' || r.object_name || ': ' || r.status);
    END LOOP;

    -- Step 7: clean up (T15)
    DBMS_OUTPUT.PUT_LINE('--- Step 7: Clean up ---');
    ROLLBACK;

    SELECT COUNT(*) INTO v_count FROM enrollments;
    DBMS_OUTPUT.PUT_LINE('Enrollments after ROLLBACK: ' || v_count);
    SELECT COUNT(*) INTO v_count FROM registrar_log WHERE logged_at >= v_start;
    DBMS_OUTPUT.PUT_LINE('Log rows from this run after ROLLBACK: ' || v_count);
END;
/
