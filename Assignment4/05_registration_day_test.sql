/* NAME: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 4*/
   
   -- PHASE 4: 05_registration_day_test
   
   -- prepare student for R1 test
   
   update students set status = 'suspended' where student_id = 7;
   
   -- prepare course for R3 test 
   
   update courses set max_students = 3 where course_id = 105;
   
   set serveroutput on;
   set verify off;
   
  declare
v_message varchar2 (200);
begin 
pr_enroll_student (10, 3, v_message);
dbms_output.put_line ('test1: '||v_message);

pr_enroll_student (1, 1, v_message);
dbms_output.put_line ('test2: '||v_message);

pr_enroll_student (16, 101, v_message);
dbms_output.put_line ('test3: '||v_message);

pr_enroll_student (7,4, v_message);
dbms_output.put_line ('test4: '||v_message);

pr_enroll_student (20, 5, v_message);
dbms_output.put_line ('test5: '||v_message);

pr_enroll_student (999, 1, v_message);
dbms_output.put_line ('test6: '||v_message);

pr_enroll_student (29, 999, v_message);
dbms_output.put_line ('test1: '||v_message);
end;
/

declare
    v_message varchar2 (200);
begin
    pr_record_score(41, 87.3, v_message);
    dbms_output.put_line('test1: '||v_message);
    
    pr_record_score(42, 91.2, v_message);
    dbms_output.put_line('test2: '||v_message);
    
    pr_record_score(46, 105, v_message);
    dbms_output.put_line('test3: '||v_message);
    
    pr_record_score(9999, 80, v_message);
    dbms_output.put_line('test4: '||v_message);
end;
/
 
declare
 v_new number;
 v_old number;
begin
-- test1
pr_recalculate_gpa (1001, v_old, v_new);
dbms_output.put_line ('the new '||v_new);
 dbms_output.put_line ('the old '||v_old);
 
 --test 2
 pr_recalculate_gpa (10, v_old, v_new);
dbms_output.put_line ('the new '||v_new);
 dbms_output.put_line ('the old '||v_old);
 end;
 /
 
begin
pr_courses_report('Computer Science');
end;
/

-- query count rows per action for this run

select action, count(*) as total_rows from registrar_log group by action order by action;

-- check all functions and procedure are valid

select object_name, object_type, status from user_objects where object_type in ('FUNCTION', 'PROCEDURE') order by object_type, object_name;

-- rollback the test change

select count (*) as total_erollment from enrollments;

-- verify the student and course data

select student_id, status, gpa from students  where student_id=7;
select course_id, max_students from courses where course_id = 105;

select count(*) as total_logs from registrar_log;