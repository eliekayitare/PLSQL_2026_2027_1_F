-- =====================================================
-- assignment 6: guarding the registrar data
-- phase 5: go-live integration test
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================

set serveroutput on size unlimited;
set linesize 200;

-- g1 to g17 run inside one transaction
declare
v_count number;
v_score number;
v_grade varchar2(2);
v_status varchar2(20);
v_first varchar2(100);
v_last varchar2(100);
v_email varchar2(200);
v_date date;
v_enrollment_id number;
v_student_id number;
v_course_id number;
v_error number;
v_insert number;
v_update number;
v_delete number;
begin
dbms_output.put_line('===== GO-LIVE TESTS =====');

-- g1: correct existing grades
update enrollments set score = score where score is not null;
select count(*) into v_count 
from enrollments 
where score is not null and nvl(grade, '?') <> 
case 
when score >= 90 then 'A' 
when score >= 80 then 'B' 
when score >= 70 then 'C' 
when score >= 60 then 'D' 
else 'F' 
end;
if sql%rowcount = 1 and v_count = 0 then
dbms_output.put_line('g1 pass: grade mismatches = 0');
else
dbms_output.put_line('g1 fail: grade mismatches = ' || v_count);
end if;

-- g2: insert student with unformatted names and email
begin
select nvl(max(student_id), 0) + 1 
into v_student_id 
from students;
insert into students (student_id, first_name, last_name, email) 
values (v_student_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');
select first_name, last_name, email, status 
into v_first, v_last, v_email, v_status 
from students 
where student_id = v_student_id;
if v_first = 'Jane' and v_last = 'Doe' and v_email = 'jane.doe@email.com' and v_status = 'Active' then
dbms_output.put_line('g2 pass: student data formatted');
else
dbms_output.put_line('g2 fail: student formatting');
end if;

exception
when others then dbms_output.put_line('g2 fail: ' || sqlerrm);
end;

-- g3: reject invalid email
begin
insert into students (student_id, first_name, last_name, email) 
values (v_student_id + 1, 'Test', 'Email', 'invalidemail');
dbms_output.put_line('g3 fail: invalid email accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_student then dbms_output.put_line('g3 pass: invalid email rejected');
else dbms_output.put_line('g3 fail: ' || sqlerrm);
end if;
end;

-- g4: reject invalid student status
begin
insert into students (student_id, first_name, last_name, email, status) 
values (v_student_id + 2, 'Test', 'Status', 'test.status@email.com', 'Expelled');
dbms_output.put_line('g4 fail: invalid status accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_student then dbms_output.put_line('g4 pass: invalid status rejected');
else dbms_output.put_line('g4 fail: ' || sqlerrm);
end if;
end;

-- g5: insert enrollment without date and status
begin
select nvl(max(enrollment_id), 0) + 1 
into v_enrollment_id 
from enrollments;

select course_id into v_course_id 
from courses 
where course_id = 103;
insert into enrollments (enrollment_id, student_id, course_id) 
values (v_enrollment_id, 1010, v_course_id);
select enrollment_date, status 
into v_date, v_status 
from enrollments 
where enrollment_id = v_enrollment_id;
if trunc(v_date) = trunc(sysdate) and v_status = 'Active' then dbms_output.put_line('g5 pass: date and status defaulted');
else dbms_output.put_line('g5 fail: date or status incorrect');
end if;

exception
when others then dbms_output.put_line('g5 fail: ' || sqlerrm);
end;

-- g6: reject low gpa for 500-level course
begin
insert into enrollments (enrollment_id, student_id, course_id) 
values (v_enrollment_id + 1, 1016, 110);
dbms_output.put_line('g6 fail: low gpa accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_gpa_too_low then dbms_output.put_line('g6 pass: low gpa rejected');
else dbms_output.put_line('g6 fail: ' || sqlerrm);
end if;
end;

-- g7: suspend student and cascade enrollments
begin
update students set status = 'Suspended' where student_id = 1049;
select count(*) into v_count 
from enrollments 
where student_id = 1049 and status = 'Dropped';
if v_count = 1 then dbms_output.put_line('g7 pass: 1 enrollment dropped');
else dbms_output.put_line('g7 fail: dropped enrollments = ' || v_count);
end if;

exception
when others then dbms_output.put_line('g7 fail: ' || sqlerrm);
end;

-- g8: reject enrollment for suspended student
begin
insert into enrollments (enrollment_id, student_id, course_id) 
values (v_enrollment_id + 2, 1049, 105);
dbms_output.put_line('g8 fail: suspended student enrolled');

exception
when others then
if sqlcode = trg_support_pkg.c_err_student_not_active then dbms_output.put_line('g8 pass: suspended student rejected');
else dbms_output.put_line('g8 fail: ' || sqlerrm);
end if;
end;

-- g9: reduce course capacity to 3
begin
update courses set max_students = 3 
where course_id = 115;
select count(*) into v_count 
from enrollments 
where course_id = 115 and status = 'Active';
if v_count = 3 then dbms_output.put_line('g9 pass: 3 active enrollments');
else dbms_output.put_line('g9 fail: active enrollments = ' || v_count);
end if;

exception
when others then dbms_output.put_line('g9 fail: ' || sqlerrm);
end;

-- g10: reject enrollment when course is full
begin
insert into enrollments (enrollment_id, student_id, course_id) 
values (v_enrollment_id + 3, 1020, 115);
dbms_output.put_line('g10 fail: full course accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_course_full then dbms_output.put_line('g10 pass: full course rejected');
else dbms_output.put_line('g10 fail: ' || sqlerrm);
end if;
end;

-- g11: reject capacity below active enrollment count
begin
update courses set max_students = 2 where course_id = 115;
dbms_output.put_line('g11 fail: low capacity accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_capacity_too_low then dbms_output.put_line('g11 pass: low capacity rejected');
else dbms_output.put_line('g11 fail: ' || sqlerrm);
end if;
end;

-- g12: round score and calculate grade
begin
update enrollments set score = 87.3 where enrollment_id = v_enrollment_id;
select score, grade 
into v_score, v_grade 
from enrollments 
where enrollment_id = v_enrollment_id;
if v_score = 87.5 and v_grade = 'B' then dbms_output.put_line('g12 pass: score = 87.5, grade = B');
else dbms_output.put_line('g12 fail: score or grade incorrect');
end if;

exception
when others then dbms_output.put_line('g12 fail: ' || sqlerrm);
end;

-- g13: reject score above 100
begin
update enrollments set score = 105 where enrollment_id = 5;
dbms_output.put_line('g13 fail: invalid score accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_score then dbms_output.put_line('g13 pass: invalid score rejected');
else dbms_output.put_line('g13 fail: ' || sqlerrm);
end if;
end;

-- g14: reject grade-only update
begin
update enrollments set grade = 'A' where enrollment_id = 5;
dbms_output.put_line('g14 fail: grade-only update accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_grade_change then dbms_output.put_line('g14 pass: grade-only update rejected');
else dbms_output.put_line('g14 fail: ' || sqlerrm);
end if;
end;

-- g15: prevent deletion of a course with enrollments
begin
delete from courses where course_id = 101;
dbms_output.put_line('g15 fail: course deletion accepted');

exception
when others then
if sqlcode = trg_support_pkg.c_err_course_in_use then dbms_output.put_line('g15 pass: course deletion rejected');
else dbms_output.put_line('g15 fail: ' || sqlerrm);
end if;
end;

-- g16: maintenance mode blocks enrollment changes
begin
trg_support_pkg.set_maintenance_mode(true);
begin
delete from enrollments where enrollment_id = 75;
dbms_output.put_line('g16 fail: deletion accepted during maintenance');

exception
when others then
if sqlcode = trg_support_pkg.c_err_maintenance_mode then dbms_output.put_line('g16 pass: maintenance mode blocked deletion');
else dbms_output.put_line('g16 fail: ' || sqlerrm);
end if;
end;
trg_support_pkg.set_maintenance_mode(false);
end;

-- g17: verify audit counts
select count(case when action = 'I' then 1 end), count(case when action = 'U' then 1 end), count(case when action = 'D' then 1 end) into v_insert, v_update, v_delete from enrollment_audit;
dbms_output.put_line('g17 audit counts: I=' || v_insert || ', U=' || v_update || ', D=' || v_delete);
if v_insert = 1 and v_update = 73 and v_delete = 0 then dbms_output.put_line('g17 pass');
else dbms_output.put_line('g17 fail: expected I=1, U=73, D=0');
end if;

-- display audit report before rollback
report_pkg.audit_report(trunc(systimestamp));
end;
/

-- rollback all test changes
rollback;

-- g18: verify original database restored
declare
v_enrollments number;
v_students number;
v_capacity number;
v_audit number;
begin
select count(*) into v_enrollments from enrollments;
select count(*) into v_students from students;
select max_students into v_capacity from courses where course_id = 115;
select count(*) into v_audit from enrollment_audit;
if v_enrollments = 75 and v_students = 50 and v_capacity = 35 and v_audit = 0 then
dbms_output.put_line('g18 pass: database restored');
else
dbms_output.put_line('g18 fail: enrollments=' || v_enrollments || ', students=' || v_students || ', capacity=' || v_capacity || ', audit=' || v_audit);
end if;
end;
/