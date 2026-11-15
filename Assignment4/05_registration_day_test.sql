-- ============================================================
-- 05_registration_day_test.sql (Phase 4)
-- ============================================================
-- ==============================================================================
-- FILE: 05_registration_day_test.sql
-- PURPOSE: Phase 4 - Registration Day integration test script simulating workflow and verification.
-- AUTHOR: MARARA Ishimwe  ID: 20251SEN045
-- RULES: R1, R2, R3, R4, R5, R6, R7, R8, R9
-- ==============================================================================

set serveroutput on
declare
v_msg varchar2(200);
v_old number;
v_new number;
v_enroll_id number;
begin
update students set status = 'Suspended' where student_id = 1049;
update courses set max_students = 3 where course_id = 115;
for r in (
select 1010 as sid, 103 as cid from dual union all
select 1001, 101 from dual union all
select 1016, 110 from dual union all
select 1049, 104 from dual union all
select 1020, 115 from dual union all
select 9999, 101 from dual union all
select 1030, 999 from dual
) loop
pr_enroll_student(r.sid, r.cid, v_msg);
dbms_output.put_line(v_msg);
end loop;
begin
select enrollment_id into v_enroll_id from enrollments where student_id = 1010 and course_id = 103;
pr_record_score(v_enroll_id, 87.3, v_msg);
dbms_output.put_line(v_msg);
exception
when no_data_found then
null;
end;
pr_record_score(3, 91.2, v_msg);
dbms_output.put_line(v_msg);
pr_record_score(5, 105, v_msg);
dbms_output.put_line(v_msg);
pr_record_score(9999, 80, v_msg);
dbms_output.put_line(v_msg);
pr_recalculate_gpa(1001, v_old, v_new);
dbms_output.put_line('1001 gpa: ' || v_old || ' -> ' || v_new);
pr_recalculate_gpa(1010, v_old, v_new);
dbms_output.put_line('1010 gpa: ' || v_old || ' -> ' || v_new);
pr_course_report('Computer Science');
for r in (select action, count(*) as cnt from registrar_log group by action) loop
dbms_output.put_line('log ' || r.action || ': ' || r.cnt);
end loop;
for r in (select object_name, status from user_objects where object_type in ('FUNCTION', 'PROCEDURE')) loop
dbms_output.put_line(r.object_name || ': ' || r.status);
end loop;
rollback;
for r in (select count(*) as cnt from enrollments) loop
dbms_output.put_line('enrollments count after rollback: ' || r.cnt);
end loop;
for r in (select count(*) as cnt from registrar_log) loop
dbms_output.put_line('registrar_log count after rollback: ' || r.cnt);
end loop;
end;
/



select count(*) as enrollment_rows_after_rollback
from enrollments;

select count(*) as registrar_log_rows_after_rollback
from registrar_log;