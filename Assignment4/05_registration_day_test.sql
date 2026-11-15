SET SERVEROUTPUT ON;

-- ===========================================
-- REGISTRATION DAY: integration test of the Registrar Module
-- Purpose : runs seven enrollment requests, four score entries and two GPA
--           recalculations in one transaction, then rolls everything back
-- Rules   : R1 to R9 (through the module's functions and procedures)
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================

-- BEFORE the test: the starting numbers, to compare with step 7
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before    FROM registrar_log;

DECLARE
    v_msg    VARCHAR2(200);
    v_enr_id enrollments.enrollment_id%TYPE;
    v_old    students.gpa%TYPE;
    v_new    students.gpa%TYPE;
    v_n      NUMBER := 0;
BEGIN
    -- Step 1: test conditions
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id = 115;

    -- Step 2: the seven enrollment requests, from a cursor FOR loop
    FOR r IN (SELECT 1010 AS sid, 103 AS cid FROM dual UNION ALL
              SELECT 1001, 101 FROM dual UNION ALL
              SELECT 1016, 110 FROM dual UNION ALL
              SELECT 1049, 104 FROM dual UNION ALL
              SELECT 1020, 115 FROM dual UNION ALL
              SELECT 9999, 101 FROM dual UNION ALL
              SELECT 1030, 999 FROM dual) LOOP
        v_n := v_n + 1;
        pr_enroll_student(r.sid, r.cid, v_msg);
        DBMS_OUTPUT.PUT_LINE('T' || v_n || ': ' || v_msg);
    END LOOP;

    -- Step 3: scores
    -- the enrollment ID of the new enrollment is found with SQL, not typed
    SELECT enrollment_id
      INTO v_enr_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);  DBMS_OUTPUT.PUT_LINE('T8 : ' || v_msg);
    pr_record_score(3,        91.2, v_msg);  DBMS_OUTPUT.PUT_LINE('T9 : ' || v_msg);
    pr_record_score(5,        105,  v_msg);  DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);
    pr_record_score(9999,     80,   v_msg);  DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);

    -- Step 4: GPA of students 1001 and 1010, old and new values
    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('T12: GPA of 1001: ' || v_old || ' -> ' || v_new);
    pr_recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('T13: GPA of 1010: ' || v_old || ' -> ' || v_new);

    -- Step 5: report for Computer Science
    pr_course_report('Computer Science');
END;
/

-- Step 6: verification, still inside the same transaction
-- 6a: rows in the log per action for this run (T14)
SELECT action, COUNT(*) AS rows_logged
FROM registrar_log
GROUP BY action
ORDER BY action;

-- 6b: all my functions and procedures must be VALID
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- Step 7: clean up. ROLLBACK undoes every change of this test.
-- COMMIT would have kept the new enrollment, the scores, the GPAs and the log rows.
ROLLBACK;

-- 7a: enrollments are back to the starting number (T15)
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;

-- 7b: no rows from the test are left in the log
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;

-- 7c: the test conditions are undone too
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;