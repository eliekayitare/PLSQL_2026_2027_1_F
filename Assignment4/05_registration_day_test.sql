-- ============================================================
-- File    : 05_registration_day_test.sql
-- Phase   : 4 - Registration Day integration test
-- Author  : Marvin Sharangabo | ID: 29729
-- Course  : INSY 8311 - Database Development with PL/SQL
-- Note    : runs as one transaction and ends with ROLLBACK,
--           so it can be run again and again with the same results
-- ============================================================
SET SERVEROUTPUT ON;

DECLARE
    v_message       VARCHAR2(200);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;
BEGIN
    -- --------------------------------------------------------
    -- Step 1: test conditions
    -- --------------------------------------------------------
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

    -- --------------------------------------------------------
    -- Step 2: the seven enrollment requests (T1 to T7)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests ---');

    FOR r_req IN (SELECT 1 AS test_no, 1010 AS student_id, 103 AS course_id FROM dual
                  UNION ALL SELECT 2, 1001, 101 FROM dual
                  UNION ALL SELECT 3, 1016, 110 FROM dual
                  UNION ALL SELECT 4, 1049, 104 FROM dual
                  UNION ALL SELECT 5, 1020, 115 FROM dual
                  UNION ALL SELECT 6, 9999, 101 FROM dual
                  UNION ALL SELECT 7, 1030, 999 FROM dual
                   ORDER BY 1)        -- 1 = the first column (test_no)
    LOOP
        pr_enroll_student(r_req.student_id, r_req.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE('T' || r_req.test_no || ': ' || v_message);
    END LOOP;

    -- --------------------------------------------------------
    -- Step 3: scores (T8 to T11)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');

    -- Find the new enrollment of student 1010 in course 103 with SQL
    SELECT enrollment_id INTO v_enrollment_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8 : ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9 : ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);

    -- --------------------------------------------------------
    -- Step 4: GPA recalculation (T12 and T13)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA ---');

    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12: GPA of 1001: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13: GPA of 1010: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- --------------------------------------------------------
    -- Step 5: report
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Step 5: report ---');
    pr_course_report('Computer Science');
END;
/

-- ------------------------------------------------------------
-- Step 6: verification (still inside the same transaction)
-- ------------------------------------------------------------

-- T14: number of log rows per action for this run
SELECT action, COUNT(*) AS log_rows
FROM   registrar_log
GROUP  BY action
ORDER  BY action;

-- All functions (FN_) and procedures (PR_) of the module must be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND    SUBSTR(object_name, 1, 3) IN ('FN_', 'PR_')
ORDER  BY object_type, object_name;

-- ------------------------------------------------------------
-- Step 7: clean up, then prove that everything is back (T15)
-- ------------------------------------------------------------
ROLLBACK;

SELECT COUNT(*) AS enrollment_rows FROM enrollments;

SELECT COUNT(*) AS log_rows FROM registrar_log;
