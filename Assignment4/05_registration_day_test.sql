
set serveroutput on;

declare
    v_message       varchar2(200);
    v_enrollment_id enrollments.enrollment_id%type;
    v_old_gpa       students.gpa%type;
    v_new_gpa       students.gpa%type;
begin
    -- step 1: prepare test data
    update students
    set status = 'Active'
    where student_id in (1001, 1010, 1016, 1020, 1030);

    update students
    set status = 'Suspended'
    where student_id = 1049;

    update courses
    set max_students = 3
    where course_id = 115;

    -- step 2: enrollment requests
    dbms_output.put_line('--- step 2: enrollment requests ---');

    pr_enroll_student(1010, 103, v_message);
    dbms_output.put_line('t1: ' || v_message);

    pr_enroll_student(1001, 101, v_message);
    dbms_output.put_line('t2: ' || v_message);

    pr_enroll_student(1016, 110, v_message);
    dbms_output.put_line('t3: ' || v_message);

    pr_enroll_student(1049, 104, v_message);
    dbms_output.put_line('t4: ' || v_message);

    pr_enroll_student(1020, 115, v_message);
    dbms_output.put_line('t5: ' || v_message);

    pr_enroll_student(9999, 101, v_message);
    dbms_output.put_line('t6: ' || v_message);

    pr_enroll_student(1030, 999, v_message);
    dbms_output.put_line('t7: ' || v_message);

    -- step 3: record scores
    dbms_output.put_line('--- step 3: scores ---');

    begin
        select enrollment_id
        into v_enrollment_id
        from enrollments
        where student_id = 1010
        and course_id = 103;

        pr_record_score(v_enrollment_id, 87.3, v_message);
        dbms_output.put_line('t8: ' || v_message);

    exception
        when no_data_found then
            dbms_output.put_line(
                't8: score skipped - enrollment not found'
            );
    end;

    pr_record_score(3, 91.2, v_message);
    dbms_output.put_line('t9: ' || v_message);
    pr_record_score(5, 105, v_message);
    dbms_output.put_line('t10: ' || v_message);
    pr_record_score(9999, 80, v_message);
    dbms_output.put_line('t11: ' || v_message);

    -- step 4: recalculate gpa
    dbms_output.put_line('--- step 4: gpa ---');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    dbms_output.put_line(
        't12: gpa of 1001: ' ||
        to_char(v_old_gpa, 'fm0.00') || ' -> ' ||
        to_char(v_new_gpa, 'fm0.00')
    );
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    dbms_output.put_line(
        't13: gpa of 1010: ' ||
        to_char(v_old_gpa, 'fm0.00') || ' -> ' ||
        to_char(v_new_gpa, 'fm0.00')
    );

    -- step 5: generate course report
    dbms_output.put_line('--- step 5: report ---');

    pr_course_report('Computer Science');

end;
/

-- check registrar log
select action, count(*) as log_rows
from registrar_log
group by action
order by action;

-- check functions and procedures
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
and substr(object_name, 1, 3) in ('FN_', 'PR_')
order by object_type, object_name;

-- undo uncommitted changes
rollback;

-- check remaining records
select count(*) as enrollment_rows from enrollments;

select count(*) as log_rows from registrar_log;
