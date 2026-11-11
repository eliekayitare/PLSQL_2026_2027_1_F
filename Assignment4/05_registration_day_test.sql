-- =========================================================
-- Assignment 4: Registrar Module
-- Script  : 05_registration_day_test.sql (Phase 4)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- Note    : one transaction, ends with ROLLBACK (re-runnable).
--           No COMMIT anywhere in this script.
-- =========================================================
SET SERVEROUTPUT ON

-- ---------------------------------------------------------
-- Step 1: Test conditions
-- ---------------------------------------------------------
BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
    DBMS_OUTPUT.PUT_LINE('STEP 1: student 1049 set to Suspended, course 115 max_students set to 3');
END;
/

-- ---------------------------------------------------------
-- Step 2: Enrollment requests (cursor FOR loop over a request list)
-- ---------------------------------------------------------
DECLARE
    v_msg VARCHAR2(200);
BEGIN
    DBMS_OUTPUT.PUT_LINE('STEP 2: Enrollment requests');
    FOR req IN (SELECT req_no, student_id, course_id
                FROM  (SELECT 1 AS req_no, 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
                       SELECT 2, 1001, 101 FROM dual UNION ALL
                       SELECT 3, 1016, 110 FROM dual UNION ALL
                       SELECT 4, 1049, 104 FROM dual UNION ALL
                       SELECT 5, 1020, 115 FROM dual UNION ALL
                       SELECT 6, 9999, 101 FROM dual UNION ALL
                       SELECT 7, 1030, 999 FROM dual)
                ORDER BY req_no)
    LOOP
        pr_enroll_student(req.student_id, req.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE('  T' || req.req_no || ': Enroll ' || req.student_id
                             || ' in ' || req.course_id || ' -> ' || v_msg);
    END LOOP;
END;
/

-- ---------------------------------------------------------
-- Step 3: Scores (the enrollment_id of 1010 in 103 is found with SQL)
-- ---------------------------------------------------------
DECLARE
    v_msg    VARCHAR2(200);
    v_enr_id enrollments.enrollment_id%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('STEP 3: Scores');

    SELECT enrollment_id
    INTO   v_enr_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('  T8 : Score 87.3 for 1010 in 103 (enrollment ' || v_enr_id || ') -> ' || v_msg);

    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('  T9 : Score 91.2 for enrollment 3    -> ' || v_msg);

    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('  T10: Score 105 for enrollment 5     -> ' || v_msg);

    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('  T11: Score 80 for enrollment 9999   -> ' || v_msg);
END;
/

-- ---------------------------------------------------------
-- Step 4: GPA recalculation
-- ---------------------------------------------------------
DECLARE
    v_old students.gpa%TYPE;
    v_new students.gpa%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('STEP 4: GPA recalculation');

    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('  T12: Student 1001 GPA ' || TO_CHAR(v_old, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

    pr_recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('  T13: Student 1010 GPA ' || TO_CHAR(v_old, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
END;
/

-- ---------------------------------------------------------
-- Step 5: Report
-- ---------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('STEP 5: Course report');
    pr_course_report('Computer Science');
END;
/

-- ---------------------------------------------------------
-- Step 6: Verification (SQL)
-- ---------------------------------------------------------
-- T14: log rows per action for this run
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
GROUP  BY action
ORDER  BY action;

-- All functions and procedures of the module must be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                       'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

-- ---------------------------------------------------------
-- Step 7: Clean up
-- ---------------------------------------------------------
ROLLBACK;

-- T15: after the rollback
SELECT (SELECT COUNT(*) FROM enrollments)   AS enrollments_after_rollback,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows_after_rollback,
       (SELECT status FROM students WHERE student_id = 1049)     AS status_1049,
       (SELECT max_students FROM courses WHERE course_id = 115)  AS max_students_115
FROM   dual;