-- ============================================================
-- Project : INSY 8311 - Assignment 4: Registrar Module
-- File    : 05_registration_day_test.sql
-- Phase   : 4 - Registration Day integration test
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- Note    : one transaction that ends in ROLLBACK, so it can be
--           run again and again with the same results.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    -- Test conditions and test data (from the assignment's test table)
    c_suspended_student CONSTANT students.student_id%TYPE      := 1049;
    c_small_course      CONSTANT courses.course_id%TYPE        := 115;
    c_small_capacity    CONSTANT courses.max_students%TYPE     := 3;
    c_new_student       CONSTANT students.student_id%TYPE      := 1010;
    c_new_course        CONSTANT courses.course_id%TYPE        := 103;
    c_department        CONSTANT courses.department%TYPE       := 'Computer Science';

    v_message        VARCHAR2(200);
    v_enrollment_id  enrollments.enrollment_id%TYPE;
    v_old_gpa        students.gpa%TYPE;
    v_new_gpa        students.gpa%TYPE;
    v_enr_before     NUMBER;
    v_log_before     NUMBER;
    v_enr_after      NUMBER;
    v_log_after      NUMBER;
    v_log_total      NUMBER;
    v_invalid_count  NUMBER := 0;
BEGIN
    SELECT COUNT(*) INTO v_enr_before FROM enrollments;
    SELECT COUNT(*) INTO v_log_before FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('===== REGISTRATION DAY =====');
    DBMS_OUTPUT.PUT_LINE('Enrollments at start: ' || v_enr_before
                         || ' | log rows at start: ' || v_log_before);

    -- --------------------------------------------------------
    -- Step 1: test conditions
    -- --------------------------------------------------------
    UPDATE students SET status = 'Suspended' WHERE student_id = c_suspended_student;
    UPDATE courses  SET max_students = c_small_capacity WHERE course_id = c_small_course;
    DBMS_OUTPUT.PUT_LINE('--- Step 1: student ' || c_suspended_student
                         || ' suspended, course ' || c_small_course
                         || ' limited to ' || c_small_capacity || ' seats');

    -- --------------------------------------------------------
    -- Step 2: the seven enrollment requests (T1 to T7)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests');
    FOR r IN (SELECT 'T1' AS test_id, 1010 AS student_id, 103 AS course_id FROM dual
              UNION ALL SELECT 'T2', 1001, 101 FROM dual
              UNION ALL SELECT 'T3', 1016, 110 FROM dual
              UNION ALL SELECT 'T4', 1049, 104 FROM dual
              UNION ALL SELECT 'T5', 1020, 115 FROM dual
              UNION ALL SELECT 'T6', 9999, 101 FROM dual
              UNION ALL SELECT 'T7', 1030, 999 FROM dual
              ORDER  BY 1)
    LOOP
        pr_enroll_student(r.student_id, r.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE(r.test_id || ' | Enroll ' || r.student_id
                             || ' in ' || r.course_id || ' -> ' || v_message);
    END LOOP;

    -- --------------------------------------------------------
    -- Step 3: scores (T8 to T11)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 3: scores');

    -- T8: the enrollment id of the new enrollment is found with SQL
    SELECT enrollment_id
    INTO   v_enrollment_id
    FROM   enrollments
    WHERE  student_id = c_new_student
    AND    course_id  = c_new_course;

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8  | Score 87.3 for ' || c_new_student || ' in '
                         || c_new_course || ' -> ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9  | Score 91.2 for enrollment 3 -> ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10 | Score 105 for enrollment 5 -> ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11 | Score 80 for enrollment 9999 -> ' || v_message);

    -- --------------------------------------------------------
    -- Step 4: GPA recalculation (T12 and T13)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA recalculation');

    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 | Recalculate GPA of 1001 -> '
                         || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    pr_recalculate_gpa(c_new_student, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 | Recalculate GPA of ' || c_new_student || ' -> '
                         || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- --------------------------------------------------------
    -- Step 5: report
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 5: report');
    pr_course_report(c_department);

    -- --------------------------------------------------------
    -- Step 6: verification (T14)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 6: verification');
    DBMS_OUTPUT.PUT_LINE('T14 | Log rows for this run (REGISTRAR_LOG, per action):');
    v_log_total := 0;
    FOR r IN (SELECT action, COUNT(*) AS row_count
              FROM   registrar_log
              GROUP  BY action
              ORDER  BY action)
    LOOP
        DBMS_OUTPUT.PUT_LINE('       ' || r.action || ' = ' || r.row_count);
        v_log_total := v_log_total + r.row_count;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('       total log rows = ' || v_log_total);

    DBMS_OUTPUT.PUT_LINE('USER_OBJECTS (functions and procedures):');
    FOR r IN (SELECT object_name, object_type, status
              FROM   user_objects
              WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
              ORDER  BY object_type, object_name)
    LOOP
        DBMS_OUTPUT.PUT_LINE('       ' || RPAD(r.object_type, 10) || RPAD(r.object_name, 28) || r.status);
        IF r.status <> 'VALID' THEN
            v_invalid_count := v_invalid_count + 1;
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('       invalid objects = ' || v_invalid_count);

    -- --------------------------------------------------------
    -- Step 7: clean up (T15)
    -- --------------------------------------------------------
    ROLLBACK;

    SELECT COUNT(*) INTO v_enr_after FROM enrollments;
    SELECT COUNT(*) INTO v_log_after FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('--- Step 7: after ROLLBACK');
    DBMS_OUTPUT.PUT_LINE('T15 | Enrollments: ' || v_enr_after
                         || ' (start: ' || v_enr_before || ') | log rows: ' || v_log_after
                         || ' (start: ' || v_log_before || ')');
    IF v_enr_after = v_enr_before AND v_log_after = v_log_before THEN
        DBMS_OUTPUT.PUT_LINE('       Data is back to its starting state.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('       WARNING: data differs from the starting state.');
    END IF;
END;
/
