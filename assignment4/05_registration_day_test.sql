set serveroutput on;

declare
    v_message varchar2(250);
    v_enrollment_id enrollments.enrollment_id%type;
    v_old number;
    v_new number;
    v_rows number;
    v_log_rows number;
    v_invalid number;
begin
    update students set status = 'Suspended' where student_id = 1049;
    update courses set max_students = 3 where course_id = 115;

    for r in (
        select 1 as test_no, 1010 as student_id, 103 as course_id from dual
        union all select 2, 1001, 101 from dual
        union all select 3, 1016, 110 from dual
        union all select 4, 1049, 104 from dual
        union all select 5, 1020, 115 from dual
        union all select 6, 9999, 101 from dual
        union all select 7, 1030, 999 from dual
    ) loop
        pr_enroll_student(r.student_id, r.course_id, v_message);
        dbms_output.put_line('T' || r.test_no || ': ' || v_message);
    end loop;

    select enrollment_id into v_enrollment_id
    from enrollments
    where student_id = 1010 and course_id = 103
      and enrollment_id = (select max(enrollment_id) from enrollments
                           where student_id = 1010 and course_id = 103);
    pr_record_score(v_enrollment_id, 87.3, v_message);
    dbms_output.put_line('T8: ' || v_message);

    pr_record_score(3, 91.2, v_message);
    dbms_output.put_line('T9: ' || v_message);
    pr_record_score(5, 105, v_message);
    dbms_output.put_line('T10: ' || v_message);
    pr_record_score(9999, 80, v_message);
    dbms_output.put_line('T11: ' || v_message);

    pr_recalculate_gpa(1001, v_old, v_new);
    dbms_output.put_line('T12: GPA 1001: ' || v_old || ' -> ' || v_new);
    pr_recalculate_gpa(1010, v_old, v_new);
    dbms_output.put_line('T13: GPA 1010: ' || v_old || ' -> ' || v_new);

    pr_course_report('Computer Science');

    for r in (select action, count(*) as total from registrar_log group by action order by action) loop
        dbms_output.put_line('T14: ' || r.action || ': ' || r.total);
    end loop;

    select count(*) into v_invalid from user_objects
    where object_type in ('FUNCTION', 'PROCEDURE')
      and object_name in (
          'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
          'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
          'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
          'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
      ) and status <> 'VALID';
    dbms_output.put_line('Invalid objects: ' || v_invalid);

    rollback;

    select count(*) into v_rows from enrollments;
    select count(*) into v_log_rows from registrar_log;
    dbms_output.put_line('T15: Enrollments after rollback: ' || v_rows);
    dbms_output.put_line('T15: Log rows after rollback: ' || v_log_rows);
exception
    when others then
        dbms_output.put_line('Test error: ' || sqlerrm);
        rollback;
end;
/

select count(*) as enrollments_after_rollback from enrollments;
select count(*) as registrar_log_after_rollback from registrar_log;
select object_name, object_type, status from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
  and object_name in (
      'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
      'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
      'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
      'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
  ) order by object_type, object_name;
