-- Phase 4: Registration Day Integration Test
-- Name: Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
set serveroutput on 
declare
  v_msg varchar2(200);
  v_enr enrollments.enrollment_id%type;
  v_old students.gpa%type;
  v_new students.gpa%type;
  v_start date := sysdate;
  v_count number;
  v_student_id students.student_id%type;
  v_course_id courses.course_id%type;
  v_code courses.course_code%type;
  v_status students.status%type;
  v_gpa students.gpa%type;
begin
  -- Step 1: test condition
  -- ===========================================
  dbms_output.put_line('--- Step 1: test condition ---');
  update students set status = 'Suspended' where student_id = 1049;
  update courses  set max_students = 3 where course_id  = 115;
  dbms_output.put_line('Suspended student 1049 and set course 115 to max_students = 3');

  -- Step 2: enrollment requests
  -- ===========================================
  dbms_output.put_line('--- Step 2: enrollments ---');
  for r in (select 1010 as student_id, 103 AS course_id, 'T1' as test_id from dual union all
    select 1001, 101, 'T2' from dual union all
    select 1016, 110, 'T3' from dual union all
    select 1049, 104, 'T4' from dual union all
    select 1020, 115, 'T5' from dual union all
    select 9999, 101, 'T6' from dual union all
    select 1030, 999, 'T7' from dual) loop
    pr_enroll_student(r.student_id, r.course_id, v_msg);
    dbms_output.put_line(r.student_id || ' ' || r.course_id || '  '|| r.test_id  || ' ' || v_msg);
  end loop;
  -- Step 3: scores
  -- ===========================================
  dbms_output.put_line('--- Step 3: scores ---');
  select enrollment_id into v_enr from enrollments
  where student_id = 1010 and course_id = 103 and score is null;

  pr_record_score(v_enr, 87.3, v_msg);  dbms_output.put_line(' (T8) Score 87.3 for 1010 in 103 : ' || v_enr || v_msg);
  pr_record_score(3,91.2,v_msg);  dbms_output.put_line(' (T9) Score 91.2 for enrollment 3: ' || v_enr || v_msg);
  pr_record_score(5,105,v_msg);  dbms_output.put_line(' (T10) Score 105 for enrollment 5: ' || v_enr || v_msg);
  pr_record_score(9999,80,v_msg);  dbms_output.put_line(' (T11) Score 80 for enrollment 9999: ' || v_enr || v_msg);

  -- Step 4: GPA
  -- ===========================================
  dbms_output.put_line('--- Step 4: GPA ---');
  pr_recalculate_gpa(1001, v_old, v_new);
  dbms_output.put_line('T12 (student 1001): ' || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));
  pr_recalculate_gpa(1010, v_old, v_new);
  dbms_output.put_line('T13 (student 1010): ' || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));

  -- Step 5: report
  -- ===========================================
  dbms_output.put_line('--- Step 5: report ---');
  pr_course_report('Computer Science');


-- Step 6: verification (still inside the same transaction)
-- ===========================================
dbms_output.put_line('--- Step 6:(T14)---');
  for r in (select action, count(*) as total
    from registrar_log where logged_at >= v_start
group by action order by action) loop
  dbms_output.put_line(rpad(r.action, 18) || r.total);
  end loop;
  dbms_output.put_line('--- Step 6:status ---');
  for r in (select object_name, object_type, status
  from user_objects where object_type in ('FUNCTION', 'PROCEDURE')
  and (object_name like 'FN\_%' escape '\' or object_name like 'PR\_%' escape '\') order by object_type, object_name) loop
    dbms_output.put_line(rpad(r.object_name, 28) || rpad(r.object_type, 11) || r.status);
  end loop;

-- Step 7: clean up
-- ===========================================
rollback;
dbms_output.put_line('--- Step 7: rollback ---');
select count(*) into v_count from enrollments;
  dbms_output.put_line('Enrollments after ROLLBACK: ' || v_count);
  select count(*) into v_count from registrar_log where logged_at >= v_start;
  dbms_output.put_line('Log rows from this test after ROLLBACK: ' || v_count);
end;
/

