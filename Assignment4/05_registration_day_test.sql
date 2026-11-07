-- ============================================================
-- SCRIPT: 05_registration_day_test.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 4 - Registration Day Integration Test
-- ============================================================

set serveroutput on;

declare
    v_msg             varchar2(200);
    v_new_enr_id      enrollments.enrollment_id%type;
    v_old_gpa         students.gpa%type;
    v_new_gpa         students.gpa%type;
    v_baseline_logs   number := 0;
    v_final_enr_cnt   number := 0;
    v_final_log_cnt   number := 0;
    v_invalid_objs    number := 0;
begin
    dbms_output.put_line('================================================================================');
    dbms_output.put_line('           AUCA REGISTRAR MODULE - REGISTRATION DAY INTEGRATION TEST            ');
    dbms_output.put_line('================================================================================');

    -- Capture baseline log count (if any from previous setups)
    select count(*) into v_baseline_logs from registrar_log;

    -- ------------------------------------------------------------
    -- STEP 1: Test Conditions Setup
    -- ------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 1: Applying Pre-Test Conditions ---');
    
    update students
    set status = 'Suspended'
    where student_id = 1049;

    update courses
    set max_students = 3
    where course_id = 115;

    dbms_output.put_line('Set Student 1049 status to Suspended.');
    dbms_output.put_line('Set Course 115 max_students to 3.');

    -- ------------------------------------------------------------
    -- STEP 2: Process Enrollment Requests (T1 - T7)
    -- ------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 2: Processing Enrollment Requests (T1 - T7) ---');

    for req in (
        select 'T1' as test_id, 1010 as student_id, 103 as course_id from dual union all
        select 'T2', 1001, 101 from dual union all
        select 'T3', 1016, 110 from dual union all
        select 'T4', 1049, 104 from dual union all
        select 'T5', 1020, 115 from dual union all
        select 'T6', 9999, 101 from dual union all
        select 'T7', 1030, 999 from dual
    ) loop
        pr_enroll_student(
            p_student_id => req.student_id,
            p_course_id  => req.course_id,
            p_message    => v_msg
        );
        dbms_output.put_line('[' || req.test_id || '] Enroll ' || req.student_id || ' in ' || req.course_id || ' -> ' || v_msg);
    end loop;

    -- ------------------------------------------------------------
    -- STEP 3: Record Scores (T8 - T11)
    -- ------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 3: Recording Scores (T8 - T11) ---');

    -- T8: Score 87.3 for 1010 in 103 (Find enrollment_id dynamically via SQL)
    select enrollment_id
    into v_new_enr_id
    from enrollments
    where student_id = 1010 and course_id = 103;

    pr_record_score(
        p_enrollment_id => v_new_enr_id,
        p_score         => 87.3,
        p_message       => v_msg
    );
    dbms_output.put_line('[T8]  Score 87.3 for 1010 in 103 (ID: ' || v_new_enr_id || ') -> ' || v_msg);

    -- T9: Score 91.2 for enrollment 3
    pr_record_score(
        p_enrollment_id => 3,
        p_score         => 91.2,
        p_message       => v_msg
    );
    dbms_output.put_line('[T9]  Score 91.2 for enrollment 3 -> ' || v_msg);

    -- T10: Score 105 for enrollment 5 (Out of range)
    pr_record_score(
        p_enrollment_id => 5,
        p_score         => 105,
        p_message       => v_msg
    );
    dbms_output.put_line('[T10] Score 105 for enrollment 5 -> ' || v_msg);

    -- T11: Score 80 for enrollment 9999 (Non-existent ID)
    pr_record_score(
        p_enrollment_id => 9999,
        p_score         => 80,
        p_message       => v_msg
    );
    dbms_output.put_line('[T11] Score 80 for enrollment 9999 -> ' || v_msg);

    -- ------------------------------------------------------------
    -- STEP 4: Recalculate GPAs (T12 - T13)
    -- ------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 4: Recalculating GPAs (T12 - T13) ---');

    -- T12: Recalculate GPA of 1001
    pr_recalculate_gpa(
        p_student_id => 1001,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );
    dbms_output.put_line('[T12] Recalculate GPA of 1001 -> ' || 
                         to_char(v_old_gpa, 'FM990.00') || ' -> ' || to_char(v_new_gpa, 'FM990.00'));

    -- T13: Recalculate GPA of 1010
    pr_recalculate_gpa(
        p_student_id => 1010,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );
    dbms_output.put_line('[T13] Recalculate GPA of 1010 -> ' || 
                         to_char(v_old_gpa, 'FM990.00') || ' -> ' || to_char(v_new_gpa, 'FM990.00'));

    -- ------------------------------------------------------------
    -- STEP 5: Course Performance Report for Computer Science
    -- ------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 5: Department Report for Computer Science ---');
    pr_course_report('Computer Science');

    -- ------------------------------------------------------------
    -- STEP 6: Verification (T14 - Log and Object Status)
    -- ------------------------------------------------------------
    dbms_output.put_line('--- STEP 6: Verification (T14 - Audit Log Summary) ---');
    for act in (
        select action, count(*) as cnt
        from registrar_log
        group by action
        order by action
    ) loop
        dbms_output.put_line('Log Action: ' || rpad(act.action, 18) || ' | Count: ' || act.cnt);
    end loop;

    -- Validate all procedures and functions are VALID
    select count(*)
    into v_invalid_objs
    from user_objects
    where object_name in (
        'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
        'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
        'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
        'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
    ) and status != 'VALID';

    if v_invalid_objs = 0 then
        dbms_output.put_line('Schema Health: All 12 module functions and procedures are VALID.');
    else
        dbms_output.put_line('Schema Health: WARNING! ' || v_invalid_objs || ' object(s) are INVALID.');
    end if;

    -- ------------------------------------------------------------
    -- STEP 7: Transaction Cleanup and Rollback Verification (T15)
    -- ------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 7: Cleanup & Rollback (T15) ---');
    rollback;

    select count(*) into v_final_enr_cnt from enrollments;
    select count(*) into v_final_log_cnt from registrar_log;

    dbms_output.put_line('After ROLLBACK -> Enrollments Count : ' || v_final_enr_cnt || ' (Expected: 75)');
    dbms_output.put_line('After ROLLBACK -> Log Rows Count     : ' || v_final_log_cnt || ' (Expected: ' || v_baseline_logs || ')');

    if v_final_enr_cnt = 75 and v_final_log_cnt = v_baseline_logs then
        dbms_output.put_line('[T15] Verification: SUCCESS - All transactional changes safely rolled back.');
    else
        dbms_output.put_line('[T15] Verification: MISMATCH detected after ROLLBACK.');
    end if;
    dbms_output.put_line('================================================================================');
end;
/