-- ===========================================
-- PHASE 5.1: integration test of the four packages
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Everything runs in one transaction and ends with a rollback
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100

-- ===========================================
-- SETUP: clean counters, numbers before the test, test conditions
-- ===========================================
begin
registrar_pkg.reset_session;
end;
/

column enr_before new_value v_enr_before
column maxlog_before new_value v_maxlog_before
select (select count(*) from enrollments) as enr_before,
(select nvl(max(log_id), 0) from registrar_log) as maxlog_before
from dual;

-- no commit here, the rollback at the end undoes both updates
update students set status = 'Suspended' where student_id = 1049;
update courses set max_students = 3 where course_id = 115;

select student_id, status from students where student_id = 1049;
select course_id, course_code, max_students from courses where course_id = 115;

-- ===========================================
-- TESTS P1 to P6: enrollment
-- ===========================================
declare
v_msg varchar2(200);
begin
registrar_pkg.enroll_student(1010, 103, v_msg);
dbms_output.put_line('P1: ' || v_msg);

registrar_pkg.enroll_student(1001, 'CS101', v_msg);
dbms_output.put_line('P2: ' || v_msg);

registrar_pkg.enroll_student(1016, 'CS501', v_msg);
dbms_output.put_line('P3: ' || v_msg);

registrar_pkg.enroll_student(1049, 104, v_msg);
dbms_output.put_line('P4: ' || v_msg);

registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
dbms_output.put_line('P5: ' || v_msg);

registrar_pkg.enroll_student(1030, 'XX999', v_msg);
dbms_output.put_line('P6: ' || v_msg);
end;
/

-- ===========================================
-- TESTS P7 to P9: seats left and scores
-- ===========================================
declare
v_msg varchar2(200);
v_enr number;
v_before number;
v_after number;
begin
-- P7: both calls must give 14
dbms_output.put_line('P7: seats_left(103) = ' || reg_util_pkg.seats_left(103)
|| ' | seats_left(CS202) = ' || reg_util_pkg.seats_left('CS202'));

-- P8: the enrollment made in P1, found with sql
select max(enrollment_id)
into v_enr
from enrollments
where student_id = 1010
and course_id = 103;
registrar_pkg.record_score(v_enr, 87.3, v_msg);
dbms_output.put_line('P8: enrollment ' || v_enr || ' -> ' || v_msg);

-- P9: score 105 must be rejected and the score must not change
select score into v_before from enrollments where enrollment_id = 5;
registrar_pkg.record_score(5, 105, v_msg);
select score into v_after from enrollments where enrollment_id = 5;
dbms_output.put_line('P9: ' || v_msg);
dbms_output.put_line('P9: score before = ' || v_before || ', after = ' || v_after);
end;
/

-- ===========================================
-- TESTS P10 and P11: gpa and tuition
-- ===========================================
declare
v_old number;
v_new number;
begin
registrar_pkg.recalculate_gpa(1010, v_old, v_new);
dbms_output.put_line('P10: ' || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));

dbms_output.put_line('P11: student 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)));
dbms_output.put_line('P11: student 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
end;
/

-- ===========================================
-- TEST P12: session summary
-- ===========================================
begin
registrar_pkg.print_session_summary;
end;
/

-- ===========================================
-- TEST P14: can_enroll is private, so this call must fail with PLS-00302
-- ===========================================
-- the call is commented out after the screenshot, as the task says
-- begin
-- dbms_output.put_line(registrar_pkg.can_enroll(1010, 103));
-- end;
-- /

-- ===========================================
-- ROLLBACK, then the summary again for README question 3
-- ===========================================
rollback;

begin
registrar_pkg.print_session_summary;
end;
/

-- ===========================================
-- TEST P13: reset the counters and print them
-- ===========================================
begin
registrar_pkg.reset_session;
registrar_pkg.print_session_summary;
end;
/

-- ===========================================
-- TEST P15: proof after the rollback
-- ===========================================
select count(*) as enrollments_now,
&v_enr_before as enrollments_before
from enrollments;

select count(*) as log_rows_from_test
from registrar_log
where log_id > &v_maxlog_before;

select s.student_id, s.status, s.gpa from students s where s.student_id in (1049, 1010);

select course_id, course_code, max_students from courses where course_id = 115;