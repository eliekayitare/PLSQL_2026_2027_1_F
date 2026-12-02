-- =====================================================================
-- assignment 6 - triggers
-- script  : 06_go_live_test.sql                  (phase 5)
-- purpose : attack the tables with plain sql (no registrar_pkg) and prove
-- that the triggers enforce every rule. all tests run in one
-- transaction, then rollback.
-- run     : f5 (run script). no input is asked.
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================
set serveroutput on size unlimited

declare
v_start timestamp := systimestamp;
v_max_audit number;
v_enr_before number;
v_stu_before number;
v_max115_before number;
v_new_student students.student_id%type;
v_g5_id enrollments.enrollment_id%type;
v_count number;
v_first students.first_name%type;
v_last students.last_name%type;
v_email students.email%type;
v_status students.status%type;
v_date enrollments.enrollment_date%type;
v_score enrollments.score%type;
v_grade enrollments.grade%type;

-- prints pass when the error code is the expected one, fail otherwise
-- (only the first line of sqlerrm is printed; the ora-06512 / ora-04088
-- lines after it only show where the error came from)
procedure check_error (p_test in varchar2, p_sqlcode in number,
p_sqlerrm in varchar2, p_expected in pls_integer) is
v_first_line varchar2(4000) := regexp_substr(p_sqlerrm, '[^' || chr(10) || ']+');
begin
if p_sqlcode = p_expected then
dbms_output.put_line(p_test || ' PASS: ' || v_first_line);
else
dbms_output.put_line(p_test || ' FAIL: ' || v_first_line);
end if;
end check_error;
begin
-- starting point, used at the end to prove that everything is back
select nvl(max(audit_id), 0) into v_max_audit from enrollment_audit;
select count(*) into v_enr_before from enrollments;
select count(*) into v_stu_before from students;
select max_students into v_max115_before from courses where course_id = 115;
trg_support_pkg.set_maintenance_mode(false);
dbms_output.put_line('start: ' || v_enr_before || ' enrollments, ' || v_stu_before
|| ' students, course 115 max_students = ' || v_max115_before);
dbms_output.put_line(rpad('-', 70, '-'));

-- g1: re-save every score, the trigger corrects every grade
begin
update enrollments set score = score where score is not null;
dbms_output.put_line('G1  ' || sql%rowcount || ' rows updated');

select count(*) into v_count
from enrollments
where score is not null
and nvl(grade, '-') <> case
when score >= 90 then 'A'
when score >= 80 then 'B'
when score >= 70 then 'C'
when score >= 60 then 'D'
else 'F'
end;
dbms_output.put_line('G1  ' || case when v_count = 0 then 'PASS' else 'FAIL' end
|| ': grade mismatches now = ' || v_count);
exception
when others then dbms_output.put_line('G1  FAIL: ' || sqlerrm);
end;

-- g2: a new student is cleaned by the trigger
begin
select max(student_id) + 1 into v_new_student from students;

insert into students (student_id, first_name, last_name, email)
values (v_new_student, ' jane ', ' DOE', 'Jane.Doe@Email.com');

select first_name, last_name, email, status
into v_first, v_last, v_email, v_status
from students
where student_id = v_new_student;

dbms_output.put_line('G2  ' || case when v_first = 'Jane' and v_last = 'Doe'
and v_email = 'jane.doe@email.com' and v_status = 'Active'
then 'PASS' else 'FAIL' end
|| ': stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
exception
when others then dbms_output.put_line('G2  FAIL: ' || sqlerrm);
end;

-- g3: invalid e-mail
begin
insert into students (student_id, first_name, last_name, email)
values (v_new_student + 1, 'Jane', 'Doe', 'jane.doe-at-email');
dbms_output.put_line('G3  FAIL: no error raised');
exception
when others then
check_error('G3 ', sqlcode, sqlerrm, trg_support_pkg.c_err_invalid_student);
end;

-- g4: invalid status
begin
update students set status = 'Expelled' where student_id = 1001;
dbms_output.put_line('G4  FAIL: no error raised');
exception
when others then
check_error('G4 ', sqlcode, sqlerrm, trg_support_pkg.c_err_invalid_student);
end;

-- g5: new enrollment without date or status
begin
insert into enrollments (student_id, course_id) values (1010, 103);

-- find the new enrollment with sql
select max(enrollment_id) into v_g5_id
from enrollments
where student_id = 1010
and course_id = 103;

select enrollment_date, status into v_date, v_status
from enrollments
where enrollment_id = v_g5_id;

dbms_output.put_line('G5  ' || case when v_date = trunc(sysdate) and v_status = 'Active'
then 'PASS' else 'FAIL' end
|| ': enrollment ' || v_g5_id || ' inserted on ' || to_char(v_date, 'DD-MON-YYYY')
|| ' with status ' || v_status);
exception
when others then dbms_output.put_line('G5  FAIL: ' || sqlerrm);
end;

-- g6: 500-level course with a gpa below 3.0
begin
insert into enrollments (student_id, course_id) values (1016, 110);
dbms_output.put_line('G6  FAIL: no error raised');
exception
when others then
check_error('G6 ', sqlcode, sqlerrm, trg_support_pkg.c_err_gpa_too_low);
end;

-- g7: suspending a student drops his active enrollments (cascade)
begin
update students set status = 'Suspended' where student_id = 1049;

select count(*) into v_count
from enrollments
where student_id = 1049
and status = 'Dropped';
dbms_output.put_line('G7  ' || case when v_count >= 1 then 'PASS' else 'FAIL' end
|| ': student 1049 now has ' || v_count || ' dropped enrollment(s)');
exception
when others then dbms_output.put_line('G7  FAIL: ' || sqlerrm);
end;

-- g8: enrollment for a student who is not active
begin
insert into enrollments (student_id, course_id) values (1049, 105);
dbms_output.put_line('G8  FAIL: no error raised');
exception
when others then
check_error('G8 ', sqlcode, sqlerrm, trg_support_pkg.c_err_student_not_active);
end;

-- g9: lower course 115 to exactly its active enrollments
begin
update courses set max_students = 3 where course_id = 115;

select count(*) into v_count
from enrollments
where course_id = 115
and status = 'Active';
dbms_output.put_line('G9  PASS: allowed, course 115 has ' || v_count
|| ' active enrollments and max_students = 3');
exception
when others then dbms_output.put_line('G9  FAIL: ' || sqlerrm);
end;

-- g10: course 115 is now full
begin
insert into enrollments (student_id, course_id) values (1020, 115);
dbms_output.put_line('G10 FAIL: no error raised');
exception
when others then
check_error('G10', sqlcode, sqlerrm, trg_support_pkg.c_err_course_full);
select count(*) into v_count
from enrollments
where student_id = 1020
and course_id = 115;
dbms_output.put_line('G10 insert undone: ' || case when v_count = 0 then 'yes' else 'NO' end);
end;

-- g11: max_students below the active enrollments
begin
update courses set max_students = 2 where course_id = 115;
dbms_output.put_line('G11 FAIL: no error raised');
exception
when others then
check_error('G11', sqlcode, sqlerrm, trg_support_pkg.c_err_capacity_too_low);
end;

-- g12: the score of the g5 enrollment is rounded and the grade is derived
begin
update enrollments set score = 87.3 where enrollment_id = v_g5_id;

select score, grade into v_score, v_grade
from enrollments
where enrollment_id = v_g5_id;
dbms_output.put_line('G12 ' || case when v_score = 87.5 and v_grade = 'B'
then 'PASS' else 'FAIL' end
|| ': stored as ' || v_score || ', grade ' || v_grade);
exception
when others then dbms_output.put_line('G12 FAIL: ' || sqlerrm);
end;

-- g13: score above 100
begin
update enrollments set score = 105 where enrollment_id = 5;
dbms_output.put_line('G13 FAIL: no error raised');
exception
when others then
check_error('G13', sqlcode, sqlerrm, trg_support_pkg.c_err_invalid_score);
end;

-- g14: grade changed without the score
begin
update enrollments set grade = 'A' where enrollment_id = 5;
dbms_output.put_line('G14 FAIL: no error raised');
exception
when others then
check_error('G14', sqlcode, sqlerrm, trg_support_pkg.c_err_grade_change);
end;

-- g15: delete a course that still has enrollments
begin
delete from courses where course_id = 101;
dbms_output.put_line('G15 FAIL: no error raised');
exception
when others then
check_error('G15', sqlcode, sqlerrm, trg_support_pkg.c_err_course_in_use);
end;

-- g16: maintenance mode blocks every change on enrollments
trg_support_pkg.set_maintenance_mode(true);
begin
delete from enrollments where enrollment_id = 75;
dbms_output.put_line('G16 FAIL: no error raised');
exception
when others then
check_error('G16', sqlcode, sqlerrm, trg_support_pkg.c_err_maintenance_mode);
end;
trg_support_pkg.set_maintenance_mode(false);

-- g17: audit rows written by this run, per action
dbms_output.put_line(rpad('-', 70, '-'));
dbms_output.put_line('G17 audit rows for this run (expected I = 1, U = 73, D = 0):');
for r in (select 'I' as action, 1 as sort_order from dual
union all select 'U', 2 from dual
union all select 'D', 3 from dual
order by 2)
loop
select count(*) into v_count
from enrollment_audit
where audit_id > v_max_audit
and action = r.action;
dbms_output.put_line('    ' || r.action || ' = ' || v_count);
end loop;

-- audit report for this run
dbms_output.put_line(rpad('-', 70, '-'));
report_pkg.audit_report(v_start);

-- -----------------------------------------------------------------
-- end of the transaction
-- -----------------------------------------------------------------
rollback;
dbms_output.put_line(rpad('-', 70, '-'));
dbms_output.put_line('rollback done');

-- g18: everything is back to the original state
select count(*) into v_count from enrollments;
dbms_output.put_line('G18 enrollments       : ' || v_count || ' (before the test: ' || v_enr_before || ')');
select count(*) into v_count from students;
dbms_output.put_line('G18 students          : ' || v_count || ' (before the test: ' || v_stu_before || ')');
select max_students into v_count from courses where course_id = 115;
dbms_output.put_line('G18 course 115 seats  : ' || v_count || ' (before the test: ' || v_max115_before || ')');
select count(*) into v_count from enrollment_audit where audit_id > v_max_audit;
dbms_output.put_line('G18 test audit rows   : ' || v_count || ' (expected 0)');
end;
/

-- g18 as plain sql, for the screenshot
select count(*) as enrollments from enrollments;
select count(*) as students from students;
select course_id, max_students from courses where course_id = 115;
select student_id, status from students where student_id = 1049;