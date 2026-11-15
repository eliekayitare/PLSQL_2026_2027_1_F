
-- ===========================================
-- SCRIPT  : 05_registration_day_test.sql (Phase 4)
-- Purpose : Registration Day integration test. Sets up tricky situations, sends
--           enrollment and score requests through the module, recalculates GPAs,
--           prints the Computer Science report, checks the log, then rolls back.
-- Calls   : pr_enroll_student, pr_record_score, pr_recalculate_gpa, pr_course_report
-- Rules   : R1-R9 (all rules are exercised); the script ends with ROLLBACK as required
-- Author  : Rwigamba Irakoze Corban |  ID: 20251SEN254

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_msg    VARCHAR2(200);
    v_enr_id enrollments.enrollment_id%TYPE;
    v_old    students.gpa%TYPE;
    v_new    students.gpa%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Step 1: test conditions ---');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

    DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests ---');
    FOR r IN (SELECT 1010 AS sid, 103 AS cid FROM dual
              UNION ALL SELECT 1001, 101 FROM dual
              UNION ALL SELECT 1016, 110 FROM dual
              UNION ALL SELECT 1049, 104 FROM dual
              UNION ALL SELECT 1020, 115 FROM dual
              UNION ALL SELECT 9999, 101 FROM dual
              UNION ALL SELECT 1030, 999 FROM dual)
    LOOP
        pr_enroll_student(r.sid, r.cid, v_msg);
        DBMS_OUTPUT.PUT_LINE('Student ' || r.sid || ' / Course ' || r.cid || ' -> ' || v_msg);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');
    SELECT enrollment_id INTO v_enr_id
    FROM   enrollments
    WHERE  student_id = 1010 AND course_id = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);  DBMS_OUTPUT.PUT_LINE('1010 in 103, 87.3 -> ' || v_msg);
    pr_record_score(3,        91.2, v_msg);  DBMS_OUTPUT.PUT_LINE('Enrollment 3, 91.2 -> ' || v_msg);
    pr_record_score(5,        105,  v_msg);  DBMS_OUTPUT.PUT_LINE('Enrollment 5, 105 -> ' || v_msg);
    pr_record_score(9999,     80,   v_msg);  DBMS_OUTPUT.PUT_LINE('Enrollment 9999, 80 -> ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA recalculation ---');
    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Student 1001: ' || v_old || ' -> ' || v_new);
    pr_recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Student 1010: ' || v_old || ' -> ' || v_new);

    DBMS_OUTPUT.PUT_LINE('--- Step 5: Computer Science report ---');
    pr_course_report('Computer Science');
END;
/

-
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
GROUP BY action
ORDER BY action;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND    (object_name LIKE 'FN%' OR object_name LIKE 'PR%')
ORDER BY object_type, object_name;

-- Step 7: clean up
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback    FROM registrar_log;