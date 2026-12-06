-- ===========================================
-- PHASE 5.1: Go-Live test
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Plain sql statements only (no registrar_pkg procedures), all in one transaction
-- The script ends with a rollback and proves the data is back to its first state
-- Run the whole file with F5
-- ===========================================
set serveroutput on size unlimited
set linesize 200
set pagesize 100

-- ===========================================
-- STEP 0: the numbers before the test (used for the proof at the end)
-- ===========================================
column base_enr new_value v_base_enr
column base_stu new_value v_base_stu
column base_seats new_value v_base_seats
column base_audit new_value v_base_audit
column base_bad new_value v_base_bad
select (select count(*) from enrollments) as base_enr,
(select count(*) from students) as base_stu,
(select max_students from courses where course_id = 115) as base_seats,
(select nvl(max(audit_id), 0) from enrollment_audit) as base_audit,
(select count(*)
from enrollments
where score is not null
and (grade is null
or grade <> case
when score >= 90 then 'A'
when score >= 80 then 'B'
when score >= 70 then 'C'
when score >= 60 then 'D'
else 'F'
end)) as base_bad
from dual;

-- ===========================================
-- THE TESTS (no commit anywhere, the rollback at the end undoes all)
-- ===========================================

-- G1: touch every graded score, the trigger must repair the wrong grades
declare
v_expected number;
v_rows number;
v_bad number;
begin
select count(*) into v_expected from enrollments where score is not null;
update enrollments set score = score where score is not null;
v_rows := sql%rowcount;
select count(*)
into v_bad
from enrollments
where score is not null
and (grade is null
or grade <> case
when score >= 90 then 'A'
when score >= 80 then 'B'
when score >= 70 then 'C'
when score >= 60 then 'D'
else 'F'
end);
dbms_output.put_line('G1: ' || v_rows || ' rows updated (expected ' || v_expected || '), grade mismatches now: ' || v_bad);
if v_rows = v_expected and v_bad = 0 then
dbms_output.put_line('G1 PASS');
else
dbms_output.put_line('G1 FAIL');
end if;
end;
/

-- G2: a messy new student must be stored clean
declare
v_id number;
v_first students.first_name%type;
v_last students.last_name%type;
v_email students.email%type;
v_status students.status%type;
begin
select max(student_id) + 1 into v_id from students;
insert into students (student_id, first_name, last_name, email)
values (v_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');
select first_name, last_name, email, status
into v_first, v_last, v_email, v_status
from students
where student_id = v_id;
dbms_output.put_line('G2 stored: ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
if v_first = 'Jane' and v_last = 'Doe' and v_email = 'jane.doe@email.com' and v_status = 'Active' then
dbms_output.put_line('G2 PASS');
else
dbms_output.put_line('G2 FAIL');
end if;
end;
/

-- G3
begin
insert into students (student_id, first_name, last_name, email)
values ((select max(student_id) + 1 from students), 'John', 'Doe', 'jane.doe-at-email');
dbms_output.put_line('G3 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_student then
dbms_output.put_line('G3 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G3 FAIL: ' || sqlerrm);
end if;
end;
/

-- G4
begin
update students set status = 'Expelled' where student_id = 1001;
dbms_output.put_line('G4 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_student then
dbms_output.put_line('G4 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G4 FAIL: ' || sqlerrm);
end if;
end;
/

-- G5: no date and no status, so the trigger must fill both
declare
v_id number;
v_date enrollments.enrollment_date%type;
v_status enrollments.status%type;
begin
v_id := enrollment_seq.nextval;
insert into enrollments (enrollment_id, student_id, course_id)
values (v_id, 1010, 103);
select enrollment_date, status
into v_date, v_status
from enrollments
where enrollment_id = v_id;
dbms_output.put_line('G5 stored: date ' || to_char(v_date, 'YYYY-MM-DD') || ', status ' || v_status);
if trunc(v_date) = trunc(sysdate) and v_status = 'Active' then
dbms_output.put_line('G5 PASS');
else
dbms_output.put_line('G5 FAIL');
end if;
end;
/

-- G6
begin
insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1016, 110);
dbms_output.put_line('G6 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_gpa_too_low then
dbms_output.put_line('G6 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G6 FAIL: ' || sqlerrm);
end if;
end;
/

-- G7: Active -> Suspended, the cascade must drop the Active enrollment
declare
v_dropped number;
begin
update students set status = 'Suspended' where student_id = 1049;
select count(*) into v_dropped from enrollments where student_id = 1049 and status = 'Dropped';
dbms_output.put_line('G7: enrollments of student 1049 now Dropped: ' || v_dropped);
if v_dropped = 1 then
dbms_output.put_line('G7 PASS');
else
dbms_output.put_line('G7 FAIL');
end if;
end;
/

-- G8
begin
insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1049, 105);
dbms_output.put_line('G8 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_student_not_active then
dbms_output.put_line('G8 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G8 FAIL: ' || sqlerrm);
end if;
end;
/

-- G9: course 115 has 3 Active enrollments, so a capacity of 3 must be allowed
begin
update courses set max_students = 3 where course_id = 115;
dbms_output.put_line('G9 PASS: course 115 now has 3 seats');
exception
when others then
dbms_output.put_line('G9 FAIL: ' || sqlerrm);
end;
/

-- G10
begin
insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1020, 115);
dbms_output.put_line('G10 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_course_full then
dbms_output.put_line('G10 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G10 FAIL: ' || sqlerrm);
end if;
end;
/

-- G11
begin
update courses set max_students = 2 where course_id = 115;
dbms_output.put_line('G11 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_capacity_too_low then
dbms_output.put_line('G11 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G11 FAIL: ' || sqlerrm);
end if;
end;
/

-- G12: score 87.3 on the G5 enrollment must be stored as 87.5 with grade B
declare
v_id number;
v_score enrollments.score%type;
v_grade enrollments.grade%type;
begin
select max(enrollment_id) into v_id from enrollments where student_id = 1010 and course_id = 103;
update enrollments set score = 87.3 where enrollment_id = v_id;
select score, grade into v_score, v_grade from enrollments where enrollment_id = v_id;
dbms_output.put_line('G12 stored: ' || v_score || ' (' || v_grade || ') for enrollment ' || v_id);
if v_score = 87.5 and v_grade = 'B' then
dbms_output.put_line('G12 PASS');
else
dbms_output.put_line('G12 FAIL');
end if;
end;
/

-- G13
begin
update enrollments set score = 105 where enrollment_id = 5;
dbms_output.put_line('G13 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_score then
dbms_output.put_line('G13 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G13 FAIL: ' || sqlerrm);
end if;
end;
/

-- G14
begin
update enrollments set grade = 'A' where enrollment_id = 5;
dbms_output.put_line('G14 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_grade_change then
dbms_output.put_line('G14 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G14 FAIL: ' || sqlerrm);
end if;
end;
/

-- G15
begin
delete from courses where course_id = 101;
dbms_output.put_line('G15 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_course_in_use then
dbms_output.put_line('G15 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G15 FAIL: ' || sqlerrm);
end if;
end;
/

-- G16: maintenance mode on, a delete must be refused, then maintenance mode off
begin
trg_support_pkg.set_maintenance_mode(true);
begin
delete from enrollments where enrollment_id = 75;
dbms_output.put_line('G16 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_maintenance_mode then
dbms_output.put_line('G16 PASS: ' || substr(sqlerrm, 1, instr(sqlerrm || chr(10), chr(10)) - 1));
else
dbms_output.put_line('G16 FAIL: ' || sqlerrm);
end if;
end;
trg_support_pkg.set_maintenance_mode(false);
end;
/

-- the audit report, before the end of the run
begin
report_pkg.audit_report;
end;
/

-- G17: the audit rows of this run, counted by action
declare
v_i number;
v_u number;
v_d number;
begin
select count(case when action = 'I' then 1 end),
count(case when action = 'U' then 1 end),
count(case when action = 'D' then 1 end)
into v_i, v_u, v_d
from enrollment_audit
where audit_id > &v_base_audit;
dbms_output.put_line('G17: I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
if v_i = 1 and v_u = 73 and v_d = 0 then
dbms_output.put_line('G17 PASS');
else
dbms_output.put_line('G17 FAIL');
end if;
end;
/

-- ===========================================
-- THE ROLLBACK, then G18: the proof that everything is back
-- ===========================================
rollback;

-- G18: the data is back to its first state
declare
v_enr number;
v_stu number;
v_seats number;
v_audit number;
v_bad number;
begin
select count(*) into v_enr from enrollments;
select count(*) into v_stu from students;
select max_students into v_seats from courses where course_id = 115;
select count(*) into v_audit from enrollment_audit where audit_id > &v_base_audit;
select count(*)
into v_bad
from enrollments
where score is not null
and (grade is null
or grade <> case
when score >= 90 then 'A'
when score >= 80 then 'B'
when score >= 70 then 'C'
when score >= 60 then 'D'
else 'F'
end);
dbms_output.put_line('G18: enrollments ' || v_enr || ', students ' || v_stu || ', seats of course 115 ' || v_seats
|| ', audit rows ' || v_audit || ', grade mismatches ' || v_bad);
if v_enr = &v_base_enr and v_stu = &v_base_stu and v_seats = &v_base_seats
and v_audit = 0 and v_bad = &v_base_bad then
dbms_output.put_line('G18 PASS');
else
dbms_output.put_line('G18 FAIL');
end if;
end;
/

select (select count(*) from enrollments) as enrollments_now,
(select count(*) from students) as students_now,
(select max_students from courses where course_id = 115) as seats_115,
(select count(*) from enrollment_audit) as audit_rows_now
from dual;