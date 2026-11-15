-- =====================================================================
-- 05_registration_day_test.sql  --  PHASE 4: Registration Day test
-- Run order: after 01 to 04. One transaction, ends with ROLLBACK.
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- =====================================================================

set serveroutput on;
rollback;

declare
    v_msg        varchar2(400);
    v_enr_before number;
    v_log_before number;
    v_enr_now    number;
    v_enr_id     enrollments.enrollment_id%type;
    v_score_b    enrollments.score%type;
    v_score_a    enrollments.score%type;
    v_old_gpa    students.gpa%type;
    v_new_gpa    students.gpa%type;
begin
    select count(*) into v_enr_before from enrollments;
    select count(*) into v_log_before from registrar_log;

    dbms_output.put_line('Before the test: ' || v_enr_before
        || ' enrollments, ' || v_log_before || ' log rows');

    -- ---------------------------------------------------------------
    -- Step 1: test conditions
    -- ---------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 1: test conditions ---');
    update students set status = 'Suspended' where student_id = 1049;
    dbms_output.put_line('Student 1049 suspended: ' || sql%rowcount || ' row');
    update courses set max_students = 3 where course_id = 115;
    dbms_output.put_line('Course 115 max_students = 3: ' || sql%rowcount || ' row');

    -- ---------------------------------------------------------------
    -- Step 2: the seven enrollment requests (cursor FOR loop)
    -- ---------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 2: enrollment requests ---');

    for r in (
        select test_no, test_id, student_id, course_id
        from (
            select 1 as test_no, 'T1' as test_id, 1010 as student_id, 103 as course_id from dual
            union all select 2, 'T2', 1001, 101 from dual
            union all select 3, 'T3', 1016, 110 from dual
            union all select 4, 'T4', 1049, 104 from dual
            union all select 5, 'T5', 1020, 115 from dual
            union all select 6, 'T6', 9999, 101 from dual
            union all select 7, 'T7', 1030, 999 from dual
        )
        order by test_no
    ) loop
        pr_enroll_student(r.student_id, r.course_id, v_msg);
        dbms_output.put_line(r.test_id || '  student ' || rpad(r.student_id, 5)
            || ' course ' || rpad(r.course_id, 4) || ' -> ' || v_msg);
    end loop;

    -- ---------------------------------------------------------------
    -- Step 3: scores
    -- ---------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 3: scores ---');

    -- the id of the new enrollment is looked up, never typed
    select enrollment_id into v_enr_id
    from enrollments
    where student_id = 1010 and course_id = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);
    dbms_output.put_line('T8   87.3 for 1010 in 103 (enrollment ' || v_enr_id
        || ') -> ' || v_msg);

    pr_record_score(3, 91.2, v_msg);
    dbms_output.put_line('T9   91.2 for enrollment 3 -> ' || v_msg);

    select score into v_score_b from enrollments where enrollment_id = 5;
    pr_record_score(5, 105, v_msg);
    select score into v_score_a from enrollments where enrollment_id = 5;
    dbms_output.put_line('T10  105 for enrollment 5 -> ' || v_msg
        || ' | score before=' || v_score_b || ' after=' || v_score_a);

    pr_record_score(9999, 80, v_msg);
    dbms_output.put_line('T11  80 for enrollment 9999 -> ' || v_msg);

    -- ---------------------------------------------------------------
    -- Step 4: GPA recalculation
    -- ---------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 4: GPA ---');

    for r in (
        select test_id, student_id
        from (
            select 'T12' as test_id, 1001 as student_id from dual
            union all select 'T13', 1010 from dual
        )
        order by test_id
    ) loop
        pr_recalculate_gpa(r.student_id, v_old_gpa, v_new_gpa);
        dbms_output.put_line(r.test_id || '  GPA of ' || r.student_id || ': '
            || to_char(v_old_gpa, 'FM0.00') || ' -> ' || to_char(v_new_gpa, 'FM0.00'));
    end loop;

    -- ---------------------------------------------------------------
    -- Step 5: report
    -- ---------------------------------------------------------------
    dbms_output.put_line(chr(10) || '--- STEP 5: report ---');
    pr_course_report('Computer Science');

    select count(*) into v_enr_now from enrollments;
    dbms_output.put_line(chr(10) || 'Enrollments inside the transaction: '
        || v_enr_now || ' (before the test: ' || v_enr_before || ')');
end;
/

-- ---------------------------------------------------------------------
-- Step 6: verification (still the same transaction, nothing committed)
-- ---------------------------------------------------------------------
-- T14: log rows per action for this run
select action, count(*) as log_rows
from registrar_log
group by action
order by action;

-- all functions and procedures of the module must be VALID
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
  and (object_name like 'FN\_%' escape '\' or object_name like 'PR\_%' escape '\')
order by object_type, object_name;

-- ---------------------------------------------------------------------
-- Step 7: clean up and prove it (T15)
-- ---------------------------------------------------------------------
rollback;

select count(*) as enrollments_after_rollback from enrollments;
select count(*) as log_rows_after_rollback    from registrar_log;
select status       as student_1049_status   from students where student_id = 1049;
select max_students as course_115_max        from courses  where course_id = 115;

