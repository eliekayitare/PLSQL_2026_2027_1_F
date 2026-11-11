set serveroutput on size unlimited
 
-- ===========================================
-- TASK 4: Registration Day integration test
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_start     date := sysdate;      -- used to pick out only the log rows of this run
  v_msg       varchar2(200);
  v_enr_id    enrollments.enrollment_id%type;
  v_old       students.gpa%type;
  v_new       students.gpa%type;
  v_count     number;
begin
  -- STEP 1: test conditions
  update students set status = 'Suspended' where student_id = 1049;
  update courses set max_students = 3 where course_id = 115;
  dbms_output.put_line('--- Step 1: student 1049 suspended, course 115 limited to 3 seats');
 
  -- STEP 2: enrollment requests, one cursor for loop over a query that lists them
  dbms_output.put_line('--- Step 2: enrollment requests');
  for r in (select 'T1' as test_id, 1010 as sid, 103 as cid from dual union all
            select 'T2', 1001, 101 from dual union all
            select 'T3', 1016, 110 from dual union all
            select 'T4', 1049, 104 from dual union all
            select 'T5', 1020, 115 from dual union all
            select 'T6', 9999, 101 from dual union all
            select 'T7', 1030, 999 from dual) loop
    pr_enroll_student(r.sid, r.cid, v_msg);
    dbms_output.put_line(r.test_id || ' (' || r.sid || ' in ' || r.cid || '): ' || v_msg);
  end loop;
 
  -- STEP 3: scores
  dbms_output.put_line('--- Step 3: scores');
  -- the id of the new enrollment is found with sql, not typed
  select enrollment_id into v_enr_id
  from enrollments
  where student_id = 1010 and course_id = 103;
 
  pr_record_score(v_enr_id, 87.3, v_msg);
  dbms_output.put_line('T8  (1010 in 103, 87.3): ' || v_msg);
  pr_record_score(3, 91.2, v_msg);
  dbms_output.put_line('T9  (enrollment 3, 91.2): ' || v_msg);
  pr_record_score(5, 105, v_msg);
  dbms_output.put_line('T10 (enrollment 5, 105): ' || v_msg);
  pr_record_score(9999, 80, v_msg);
  dbms_output.put_line('T11 (enrollment 9999, 80): ' || v_msg);
 
  -- STEP 4: GPA recalculation
  dbms_output.put_line('--- Step 4: GPA');
  pr_recalculate_gpa(1001, v_old, v_new);
  dbms_output.put_line('T12 (student 1001): ' || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));
  pr_recalculate_gpa(1010, v_old, v_new);
  dbms_output.put_line('T13 (student 1010): ' || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));
 
  -- STEP 5: report
  dbms_output.put_line('--- Step 5: Computer Science report');
  pr_course_report('Computer Science');
 
  -- STEP 6: verification with SQL
  dbms_output.put_line('--- Step 6: log rows per action for this run (T14)');
  for r in (select action, count(*) as total
            from registrar_log
            where logged_at >= v_start
            group by action
            order by action) loop
    dbms_output.put_line(rpad(r.action, 18) || r.total);
  end loop;
 
  dbms_output.put_line('--- Step 6: status of my functions and procedures');
  for r in (select object_name, object_type, status
            from user_objects
            where object_type in ('FUNCTION', 'PROCEDURE')
            and (object_name like 'FN\_%' escape '\' or object_name like 'PR\_%' escape '\')
            order by object_type, object_name) loop
    dbms_output.put_line(rpad(r.object_name, 28) || rpad(r.object_type, 11) || r.status);
  end loop;
 
  -- STEP 7: clean up
  rollback;
  dbms_output.put_line('--- Step 7: rolled back (T15)');
  select count(*) into v_count from enrollments;
  dbms_output.put_line('Enrollments after ROLLBACK: ' || v_count);
  select count(*) into v_count from registrar_log where logged_at >= v_start;
  dbms_output.put_line('Log rows from this test after ROLLBACK: ' || v_count);
end;
/