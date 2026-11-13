-- ==========================================
-- Phase 4: Registration Day Integration Test
-- ==========================================

SET SERVEROUTPUT ON;
DBMS_OUTPUT.ENABLE(1000000);

-- Step 1: Test conditions
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- STEP 1: SETTING TEST CONDITIONS ---');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Student 1049 Suspended. Course 115 set to max 3.');
    DBMS_OUTPUT.PUT_LINE(' ');
END;
/

-- Step 2: Enrollment requests
DECLARE
    v_msg VARCHAR2(100);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- STEP 2: ENROLLMENT REQUESTS ---');
    FOR r_req IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
        SELECT 1001, 101 FROM dual UNION ALL
        SELECT 1016, 110 FROM dual UNION ALL
        SELECT 1049, 104 FROM dual UNION ALL
        SELECT 1020, 115 FROM dual UNION ALL
        SELECT 9999, 101 FROM dual UNION ALL
        SELECT 1030, 999 FROM dual
    ) LOOP
        pr_enroll_student(r_req.student_id, r_req.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE('T' || r_req.student_id || ' in ' || r_req.course_id || ' -> ' || v_msg);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' ');
END;
/

-- Step 3: Scores
DECLARE
    v_msg VARCHAR2(100);
    v_enrol_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- STEP 3: SCORES ---');
    
    -- 1010 in 103
    SELECT enrollment_id INTO v_enrol_id FROM enrollments WHERE student_id = 1010 AND course_id = 103;
    pr_assign_score(v_enrol_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('Score 87.3 for 1010 in 103 -> ' || v_msg);

    -- enrollment 3
    pr_assign_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('Score 91.2 for enrollment 3 -> ' || v_msg);

    -- enrollment 5 (105)
    pr_assign_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('Score 105 for enrollment 5 -> ' || v_msg);

    -- enrollment 9999 (80)
    pr_assign_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('Score 80 for enrollment 9999 -> ' || v_msg);
    
    DBMS_OUTPUT.PUT_LINE(' ');
END;
/

-- Step 4: GPA
DECLARE
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- STEP 4: GPA RECALCULATION ---');
    pr_recalc_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Student 1001 GPA: ' || v_old || ' -> ' || v_new);
    
    pr_recalc_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Student 1010 GPA: ' || v_old || ' -> ' || v_new);
    DBMS_OUTPUT.PUT_LINE(' ');
END;
/

-- Step 5: Report
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- STEP 5: COURSE REPORT ---');
    pr_course_report('Computer Science');
END;
/

-- Step 6: Verification
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- STEP 6: VERIFICATION LOG ---');
    FOR r_log IN (SELECT action, COUNT(*) as cnt FROM registrar_log GROUP BY action) LOOP
        DBMS_OUTPUT.PUT_LINE(r_log.action || ': ' || r_log.cnt);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' ');
END;
/

-- Step 7: Clean up
ROLLBACK;
PROMPT --- STEP 7: ROLLBACK COMPLETE ---
PROMPT Enrollments count:
SELECT COUNT(*) AS total_enrollments FROM enrollments;
PROMPT Log rows count:
SELECT COUNT(*) AS total_logs FROM registrar_log;