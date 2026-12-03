 
  -- PHASE 5: Integration Test and Package Management 
  
  
 -- Local test data preparation
savepoint before_integration_test;
--temporarily suspend student 22
update students set status = 'Suspended' where student_id = 22;

-- temporarily make CS101 full
update courses set max_students = 4 where course_id = 101;

set serveroutput on;

declare
v_message varchar2(200);
begin
registrar_pkg.enroll_student(12, 102, v_message);
dbms_output.put_line('P1: ' || v_message);
end;
/

-- P2: Successful enrollment

declare
v_message varchar2(200);
begin
registrar_pkg.enroll_student(12, 102, v_message);
dbms_output.put_line('P2: ' || v_message);
end;
/

-- P3: Reject student with GPA below 3.0 for a 500-level course
declare
v_message varchar2(200);
begin
registrar_pkg.enroll_student(1010, 110, v_message);
dbms_output.put_line('P3: ' || v_message);
end;
/


-- P4: Reject inactive student

declare
v_message varchar2(200);
begin
registrar_pkg.enroll_student(1001, 104, v_message);
dbms_output.put_line('P4: ' || v_message);
end;
/

-- P5: Reject enrollment when course is full

declare
v_message varchar2(200);
begin
registrar_pkg.enroll_student(2, 101, v_message);
dbms_output.put_line('P5: ' || v_message);
end;
/


-- P6: Reject enrollment when course does not exist

declare
v_message varchar2(200);
begin
registrar_pkg.enroll_student(12, 'XX999', v_message);
dbms_output.put_line('P6: ' || v_message);
end;
/

-- P7: Test seats_left overloads

begin
dbms_output.put_line( 'Seats left by ID: ' || reg_util_pkg.seats_left(103) );
dbms_output.put_line( 'Seats left by code: ' || reg_util_pkg.seats_left('CS202') );
end;
/

-- P8: Record a valid score

declare
v_message varchar2(200);
begin
registrar_pkg.record_score(1, 87.3, v_message);
dbms_output.put_line('P8: ' || v_message);
end;
/

-- P9: Reject invalid score above 100

declare
v_message varchar2(200);
begin
registrar_pkg.record_score(41, 105, v_message);
dbms_output.put_line('P9: ' || v_message);
end;
/

-- P10: Recalculate student GPA

declare
v_old_gpa number;
v_new_gpa number;
begin
registrar_pkg.recalculate_gpa( 1002, v_old_gpa, v_new_gpa );
dbms_output.put_line('P10: Old GPA: ' || v_old_gpa);
dbms_output.put_line('P10: New GPA: ' || v_new_gpa);
end;
/

-- P11: Test tuition calculations

begin
dbms_output.put_line( 'Student 1001 tuition: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) );
dbms_output.put_line( 'Student 1002 tuition: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1002)) );
end;
/

-- P12: Print session summary
begin
registrar_pkg.print_session_summary;
end;
/

-- P13: Reset session 
begin
registrar_pkg.reset_session;
dbms_output.put_line('Session counters reset registrar_pkg.print_session_summary');
end;
/

-- P14: Test private routine access

declare
v_result boolean;
begin
v_result := registrar_pkg.can_enroll(12, 102);
end;
/

-- P15: Rollback and verify original data

rollback to before_integration_test;
select count(*) as total_enrollments from enrollments;
select count(*) as total_logs from registrar_log;


SELECT course_id, course_code, course_name, max_students
FROM courses
ORDER BY course_id;
