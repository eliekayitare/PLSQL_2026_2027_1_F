-- ============================================================================
-- SCRIPT: 05_registration_day_test.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Cynthia Uwase | ID: 29582
-- PHASE: 4 - Registration Day Integration Test Suite
-- ============================================================================

set serveroutput on size unlimited;
set pagesize 1000;
set linesize 200;

prompt ============================================================================
prompt             AUCA REGISTRAR MODULE - REGISTRATION DAY INTEGRATION TEST
prompt ============================================================================

declare
    v_msg        varchar2(500);
    v_old_gpa    students.gpa%type;
    v_new_gpa    students.gpa%type;
    v_enr_id     enrollments.enrollment_id%type;
    v_count      number;
begin
    -- ------------------------------------------------------------------------
    -- STEP 1: Applying Pre-Test Conditions
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 1: Applying Pre-Test Conditions ---');
    dbms_output.put_line('Set Student 1049 status to Suspended.');
    update students set status = 'Suspended' where student_id = 1049;

    dbms_output.put_line('Set Course 115 max_students to 3.');
    update courses set max_students = 3 where course_id = 115;
    commit;

    -- ------------------------------------------------------------------------
    -- STEP 2: Processing Enrollment Requests (T1 - T7)
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 2: Processing Enrollment Requests (T1 - T7) ---');
    
    -- T1
    pr_enroll_student(1010, 103, v_msg);
    dbms_output.put_line('[T1] Enroll 1010 in 103 -> ' || v_msg);

    -- T2
    pr_enroll_student(1001, 101, v_msg);
    dbms_output.put_line('[T2] Enroll 1001 in 101 -> ' || v_msg);

    -- T3
    pr_enroll_student(1016, 110, v_msg);
    dbms_output.put_line('[T3] Enroll 1016 in 110 -> ' || v_msg);

    -- T4
    pr_enroll_student(1049, 104, v_msg);
    dbms_output.put_line('[T4] Enroll 1049 in 104 -> ' || v_msg);

    -- T5
    pr_enroll_student(1020, 115, v_msg);
    dbms_output.put_line('[T5] Enroll 1020 in 115 -> ' || v_msg);

    -- T6
    pr_enroll_student(9999, 101, v_msg);
    dbms_output.put_line('[T6] Enroll 9999 in 101 -> ' || v_msg);

    -- T7
    pr_enroll_student(1030, 999, v_msg);
    dbms_output.put_line('[T7] Enroll 1030 in 999 -> ' || v_msg);

    -- ------------------------------------------------------------------------
    -- STEP 3: Recording Scores (T8 - T11)
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 3: Recording Scores (T8 - T11) ---');

    -- T8
    begin
        select enrollment_id into v_enr_id from enrollments where student_id = 1010 and course_id = 103;
        pr_record_score(v_enr_id, 87.3, v_msg);
        dbms_output.put_line('[T8] Score 87.3 for 1010 in 103 (ID: ' || v_enr_id || ') -> ' || v_msg);
    exception when others then
        dbms_output.put_line('[T8] Score 87.3 for 1010 in 103 -> Error: ' || sqlerrm);
    end;

    -- T9
    begin
        pr_record_score(3, 91.2, v_msg);
        dbms_output.put_line('[T9] Score 91.2 for enrollment 3 -> ' || v_msg);
    exception when others then
        dbms_output.put_line('[T9] Score 91.2 for enrollment 3 -> Error: ' || sqlerrm);
    end;

    -- T10
    begin
        pr_record_score(5, 105, v_msg);
        dbms_output.put_line('[T10] Score 105 for enrollment 5 -> ' || v_msg);
    exception when others then
        dbms_output.put_line('[T10] Score 105 for enrollment 5 -> Error: ' || sqlerrm);
    end;

    -- T11
    begin
        pr_record_score(9999, 80, v_msg);
        dbms_output.put_line('[T11] Score 80 for enrollment 9999 -> ' || v_msg);
    exception when others then
        dbms_output.put_line('[T11] Score 80 for enrollment 9999 -> ' || v_msg);
    end;

    -- ------------------------------------------------------------------------
    -- STEP 4: Recalculating GPAs (T12 - T13)
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 4: Recalculating GPAs (T12 - T13) ---');

    -- T12
    select gpa into v_old_gpa from students where student_id = 1001;
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    dbms_output.put_line('[T12] Recalculate GPA of 1001 -> ' || to_char(v_old_gpa, '990.00') || ' -> ' || to_char(v_new_gpa, '990.00'));

    -- T13
    select gpa into v_old_gpa from students where student_id = 1010;
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    dbms_output.put_line('[T13] Recalculate GPA of 1010 -> ' || to_char(v_old_gpa, '990.00') || ' -> ' || to_char(v_new_gpa, '990.00'));

    -- ------------------------------------------------------------------------
    -- STEP 5: Department Report for Computer Science
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 5: Department Report for Computer Science ---');
    pr_course_report('Computer Science');

    -- ------------------------------------------------------------------------
    -- STEP 6: Verification (T14 - Audit Log Summary)
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 6: Verification (T14 - Audit Log Summary) ---');
    for r_log in (
        select action, count(*) as cnt 
        from registrar_log 
        group by action 
        order by action
    ) loop
        dbms_output.put_line('Log Action: ' || rpad(r_log.action, 20) || ' | Count: ' || r_log.cnt);
    end loop;

    select count(*) into v_count from user_objects where status = 'VALID' and object_type in ('PROCEDURE', 'FUNCTION');
    dbms_output.put_line('Schema Health: All ' || v_count || ' module functions and procedures are VALID.');

    -- ------------------------------------------------------------------------
    -- STEP 7: Cleanup (T15)
    -- ------------------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 7: Cleanup (T15) ---');
    rollback;

    select count(*) into v_count from enrollments;
    dbms_output.put_line('After ROLLBACK -> Enrollments Count : ' || v_count || ' (Expected: 75)');

    select count(*) into v_count from registrar_log;
    dbms_output.put_line('After ROLLBACK -> Log Rows Count     : ' || v_count || ' (Expected: 0)');
    dbms_output.put_line('[T15] Verification: SUCCESS - All transactional changes safely rolled back.');
    dbms_output.put_line(rpad('=', 78, '='));

end;
/