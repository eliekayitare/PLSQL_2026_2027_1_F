-- =====================================================================
-- assignment 5 - registrar module 2.0
-- script  : 06_integration_test.sql              (phase 5)
-- purpose : run tests p1-p15 in one transaction, then rollback
-- run     : no substitution variables are used,
--           so sql developer will not ask for any value.
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================
set serveroutput on

-- ---------------------------------------------------------------------
-- tests p1 - p13 and p15 
-- ---------------------------------------------------------------------
declare
v_max_log  registrar_log.log_id%type;
v_msg      varchar2(400);
v_enr_id   enrollments.enrollment_id%type;
v_old_gpa  students.gpa%type;
v_new_gpa  students.gpa%type;
v_count    number;
begin

select nvl(max(log_id), 0) into v_max_log from registrar_log;

registrar_pkg.reset_session;    

-- test conditions
update students set status = 'Suspended' where student_id = 1049;
update courses  set max_students = 3     where course_id  = 115;
dbms_output.put_line('test conditions: student 1049 suspended, course 115 max_students = 3');
dbms_output.put_line('----------------------------------------------------------');

-- p1 : by id
registrar_pkg.enroll_student(1010, 103, v_msg);
dbms_output.put_line('p1  ' || v_msg);

-- p2 - p6 : by course code / id
registrar_pkg.enroll_student(1001, 'CS101', v_msg);
dbms_output.put_line('p2  ' || v_msg);

registrar_pkg.enroll_student(1016, 'CS501', v_msg);
dbms_output.put_line('p3  ' || v_msg);

registrar_pkg.enroll_student(1049, 104, v_msg);
dbms_output.put_line('p4  ' || v_msg);

registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
dbms_output.put_line('p5  ' || v_msg);

registrar_pkg.enroll_student(1030, 'XX999', v_msg);
dbms_output.put_line('p6  ' || v_msg);

-- p7 : both overloaded versions of seats_left
dbms_output.put_line('p7  seats_left(103) = ' || reg_util_pkg.seats_left(103)
|| ' | seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

-- p8 : score for the enrollment created in p1 (id found with sql)
select enrollment_id into v_enr_id
from enrollments
where student_id = 1010
and course_id  = 103;

registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
dbms_output.put_line('p8  enrollment ' || v_enr_id || ': ' || v_msg);

-- p9 : invalid score
registrar_pkg.record_score(5, 105, v_msg);
dbms_output.put_line('p9  ' || v_msg);

-- p10 : gpa
registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
dbms_output.put_line('p10 gpa 1010: ' || to_char(v_old_gpa, 'FM0.00')
|| ' -> ' || to_char(v_new_gpa, 'FM0.00'));

-- p11 : tuition
dbms_output.put_line('p11 tuition 1001 = '
|| reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
|| ' | tuition 1010 = '
|| reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

-- p12 : session summary
dbms_output.put_line('p12');
registrar_pkg.print_session_summary;

-- p13 : reset, then summary again
registrar_pkg.reset_session;
dbms_output.put_line('p13');
registrar_pkg.print_session_summary;

-- log rows written by this run (before rollback)
dbms_output.put_line('----------------------------------------------------------');
dbms_output.put_line('log rows written by this run:');
for r in (select action, count(*) as n
from registrar_log
where log_id > v_max_log
group by action
order by action)
loop
dbms_output.put_line('   ' || rpad(r.action, 16) || r.n);
end loop;

-- -----------------------------------------------------------------
-- end of the transaction
-- -----------------------------------------------------------------
rollback;
dbms_output.put_line('----------------------------------------------------------');
dbms_output.put_line('rollback done');

-- p15 : proof that everything is back
select count(*) into v_count from enrollments;
dbms_output.put_line('p15 enrollments after rollback      : ' || v_count || ' (expected 75)');

select count(*) into v_count from registrar_log where log_id > v_max_log;
dbms_output.put_line('p15 test log rows after rollback    : ' || v_count || ' (expected 0)');
end;
/

-- p15 : the same proof as plain sql (for the screenshot)
select count(*) as enrollments_after_rollback from enrollments;
select student_id, status from students where student_id = 1049;
select course_id, max_students from courses where course_id = 115;

begin
registrar_pkg.print_session_summary;
end;
/