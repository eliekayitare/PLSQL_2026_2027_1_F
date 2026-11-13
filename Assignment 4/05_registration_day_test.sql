set serveroutput on

declare

    v_message varchar2(200);
    v_enroll_id enrollments.enrollment_id%type;
    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
begin

-- step 1 ============================

    update students set status ='Suspended' where student_id = 1049;
    update courses set max_students=3 where course_id = 115;


--  step 2 ===================================
    for s in (select 1010 as student_id, 103 as course_id from dual union all
                select 1001, 101 from dual union all
                select 1016, 110 from dual union all
                select 1049, 104 from dual union all
                select 1020, 115 from dual union all
                select 9999, 101 from dual union all
                select 1030, 999 from dual) loop


        pr_enroll_student(s.student_id, s.course_id, v_message);
        dbms_output.put_line('enroll ' || s.student_id || ' in ' || s.course_id || ': ' || v_message);
    end loop;

-- step 3: scores ===========================
    select enrollment_id into v_enroll_id from enrollments where student_id = 1010 and course_id = 103;

    pr_record_score(v_enroll_id, 87.3, v_message);
    dbms_output.put_line('87.3 for 1010 in 103: ' || v_message );

    pr_record_score(3, 91.2 ,v_message);
    dbms_output.put_line('91.2 for enroll_id 3: '|| v_message);

    pr_record_score(5,105,v_message);
    dbms_output.put_line('105 for enroll id 5: '|| v_message);

    pr_record_score(9999, 80, v_message);
    dbms_output.put_line('80 for enroll id 9999: '|| v_message);


-- step 4: gpa recalculation ================
    pr_recalculate_gpa(1001,v_old_gpa,v_new_gpa);
    dbms_output.put_line('student 1001: ' || to_char(v_old_gpa, 'fm0.00') || ' -> ' || to_char(v_new_gpa, 'fm0.00'));

    pr_recalculate_gpa(1010,v_old_gpa,v_new_gpa);
    dbms_output.put_line('student 1010: ' || to_char(v_old_gpa, 'fm0.00') || ' -> ' || to_char(v_new_gpa, 'fm0.00'));

-- step 5: course report ====================
    pr_course_report('Computer Science');

end;
/

-- step 6: log summary and object status ====
select action, count(*) as num_row from registrar_log group by action;
select object_name, object_type, status from user_objects where object_type in
    ('FUNCTION','PROCEDURE') and (object_name like 'FN%' or object_name like 'PR%')
    order by object_type, object_name;

rollback;

-- step 7: verify rollback
select count(*) as enrollments_count from enrollments;
select count(*) as log_count from registrar_log;


-- select * from enrollments;