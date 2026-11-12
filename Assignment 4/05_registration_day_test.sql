--------------------------------------------------------------------------------
-- FILE: 05_registration_day_test.sql
-- PHASE: Phase 4 - Registration Day Integration Test
-- AUTHOR: Benitha Laura Iribagiza (ID: 29594)
-- PURPOSE: Simulates registration day transactions, tests validation rules,
--          records scores, recalculates GPAs, runs reports, and verifies integrity.
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_message         VARCHAR2(200);
    v_enrollment_id   enrollments.enrollment_id%TYPE;
    v_old_gpa         students.gpa%TYPE;
    v_new_gpa         students.gpa%TYPE;
BEGIN
    UPDATE students SET status = 'Active' WHERE student_id IN (1001, 1010, 1016, 1020, 1030);
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
    

    DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests ---');

    FOR r_req IN (
        SELECT * FROM (
            SELECT 1 AS test_no, 1010 AS student_id, 103 AS course_id FROM dual
            UNION ALL SELECT 2, 1001, 101 FROM dual
            UNION ALL SELECT 3, 1016, 110 FROM dual
            UNION ALL SELECT 4, 1049, 104 FROM dual
            UNION ALL SELECT 5, 1020, 115 FROM dual
            UNION ALL SELECT 6, 9999, 101 FROM dual
            UNION ALL SELECT 7, 1030, 999 FROM dual
        )
        ORDER BY test_no
    )
    LOOP
        pr_enroll_student(r_req.student_id, r_req.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE('T' || r_req.test_no || ': ' || v_message);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');

    BEGIN
        SELECT enrollment_id INTO v_enrollment_id
        FROM   enrollments
        WHERE  student_id = 1010
          AND  course_id  = 103;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN v_enrollment_id := NULL;
    END;

    IF v_enrollment_id IS NOT NULL THEN
        pr_record_score(v_enrollment_id, 87.3, v_message);
        DBMS_OUTPUT.PUT_LINE('T8 : ' || v_message);
    ELSE
        DBMS_OUTPUT.PUT_LINE('T8 : Score skipped - Enrollment not found');
    END IF;

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9 : ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);

    DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA ---');

    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12: GPA of 1001: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13: GPA of 1010: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    DBMS_OUTPUT.PUT_LINE('--- Step 5: report ---');
    pr_course_report('Computer Science');
END;
/

SELECT action, COUNT(*) AS log_rows
FROM   registrar_log
GROUP  BY action
ORDER  BY action;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND    SUBSTR(object_name, 1, 3) IN ('FN_', 'PR_')
ORDER  BY object_type, object_name;

ROLLBACK;

SELECT COUNT(*) AS enrollment_rows FROM enrollments;

SELECT COUNT(*) AS log_rows FROM registrar_log;
