-- ===========================================
-- PHASE 2: row-level validation triggers (BEFORE)
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Triggers: trg_students_validate, trg_enrollments_before_insert,
--           trg_enrollments_score, trg_courses_protect
-- Every test block ends with a rollback, so the data stays the same
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100

-- ===========================================
-- TRIGGER 2.1: trg_students_validate (rule R1)
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
begin
-- clean the names and the e-mail
:new.first_name := initcap(trim(:new.first_name));
:new.last_name := initcap(trim(:new.last_name));
:new.email := lower(trim(:new.email));

-- a missing status becomes Active
if :new.status is null then
:new.status := 'Active';
end if;

-- the e-mail needs an @ and a dot after it
if :new.email is not null
and (instr(:new.email, '@') < 2 or instr(:new.email, '.', instr(:new.email, '@')) = 0) then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'invalid e-mail ' || :new.email);
end if;

-- the status must be one of the four allowed values
if :new.status not in ('Active', 'Inactive', 'Suspended', 'Graduated') then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'invalid status ' || :new.status);
end if;
end trg_students_validate;
/

-- ===========================================
-- TRIGGER 2.2: trg_enrollments_before_insert (rules R2, R3, R11)
-- ===========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
v_status students.status%type;
v_gpa students.gpa%type;
v_code courses.course_code%type;
begin
-- R2: a missing date and status are filled in
if :new.enrollment_date is null then
:new.enrollment_date := sysdate;
end if;
if :new.status is null then
:new.status := reg_constants_pkg.c_enrollment_active;
end if;

-- max() gives null when the row does not exist, so the foreign keys keep that job
select max(status), max(gpa)
into v_status, v_gpa
from students
where student_id = :new.student_id;

select max(course_code)
into v_code
from courses
where course_id = :new.course_id;

-- R3: only Active students may be enrolled
if v_status is not null and v_status <> reg_constants_pkg.c_student_active then
trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
'student ' || :new.student_id || ' is ' || v_status);
end if;

-- R11: a 500-level course needs a GPA of at least 3.0
if v_code is not null
and to_number(regexp_substr(v_code, '[0-9]+')) >= reg_constants_pkg.c_advanced_level
and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced then
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
'student ' || :new.student_id || ' has GPA ' || to_char(nvl(v_gpa, 0), 'FM0.00') || ' for ' || v_code);
end if;
end trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER 2.3: trg_enrollments_score (rules R5, R6)
-- ===========================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
begin
-- R6: the grade can only change when the score changes
if updating('GRADE')
and nvl(:new.grade, '~') <> nvl(:old.grade, '~')
and (not updating('SCORE') or nvl(:new.score, -1) = nvl(:old.score, -1)) then
trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
'enrollment ' || :old.enrollment_id || ', change the score and not the grade');
end if;

-- R5: the score must be in range, then it is rounded
if :new.score is not null then
if :new.score < reg_constants_pkg.c_min_score or :new.score > reg_constants_pkg.c_max_score then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
case when inserting then 'insert' else 'update' end
|| ': score ' || :new.score || ' is not between 0 and 100');
end if;
:new.score := reg_util_pkg.round_score(:new.score);
end if;

-- R5: the grade always comes from the score, and it is null when the score is null
:new.grade := reg_util_pkg.letter_grade(:new.score);
end trg_enrollments_score;
/

-- ===========================================
-- TRIGGER 2.4: trg_courses_protect (rule R9)
-- ===========================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
v_count number;
begin
if deleting then
-- a course with any enrollment cannot be deleted
select count(*)
into v_count
from enrollments
where course_id = :old.course_id;

if v_count > 0 then
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
:old.course_code || ' has ' || v_count || ' enrollments');
end if;
elsif updating then
-- the new capacity cannot be lower than the Active enrollments
select count(*)
into v_count
from enrollments
where course_id = :old.course_id
and status = reg_constants_pkg.c_enrollment_active;

if :new.max_students < v_count then
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
:old.course_code || ': ' || :new.max_students || ' seats is less than '
|| v_count || ' Active enrollments');
end if;
end if;
end trg_courses_protect;
/

-- ===========================================
-- TESTS 2.1: trg_students_validate (G2, G3, G4)
-- ===========================================
-- G2: a messy new student must be stored clean, with status Active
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

-- G3: an e-mail without @ must be refused with -20101
declare
v_id number;
begin
select max(student_id) + 1 into v_id from students;
insert into students (student_id, first_name, last_name, email)
values (v_id, 'John', 'Doe', 'jane.doe-at-email');
dbms_output.put_line('G3 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_student then
dbms_output.put_line('G3 PASS: ' || sqlerrm);
else
dbms_output.put_line('G3 FAIL: ' || sqlerrm);
end if;
end;
/

-- G4: an unknown status must be refused with -20101
begin
update students set status = 'Expelled' where student_id = 1001;
dbms_output.put_line('G4 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_student then
dbms_output.put_line('G4 PASS: ' || sqlerrm);
else
dbms_output.put_line('G4 FAIL: ' || sqlerrm);
end if;
end;
/

rollback;

-- proof: Jane is gone and the data is back to 50 students
select count(*) as students_now,
count(case when last_name = 'Doe' then 1 end) as doe_rows
from students;

-- ===========================================
-- TESTS 2.2: trg_enrollments_before_insert (G5, G6, G8)
-- ===========================================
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

-- G6: student 1016 has a low GPA, so the 500-level course 110 must be refused (-20109)
begin
insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1016, 110);
dbms_output.put_line('G6 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_gpa_too_low then
dbms_output.put_line('G6 PASS: ' || sqlerrm);
else
dbms_output.put_line('G6 FAIL: ' || sqlerrm);
end if;
end;
/

-- G8: a Suspended student must be refused (-20102)
begin
update students set status = 'Suspended' where student_id = 1049;
insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1049, 105);
dbms_output.put_line('G8 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_student_not_active then
dbms_output.put_line('G8 PASS: ' || sqlerrm);
else
dbms_output.put_line('G8 FAIL: ' || sqlerrm);
end if;
end;
/

rollback;

-- proof: back to 75 enrollments and student 1049 is Active again
select (select count(*) from enrollments) as enrollments_now,
(select status from students where student_id = 1049) as status_1049
from dual;

-- ===========================================
-- TESTS 2.3: trg_enrollments_score (G1, G12, G13, G14)
-- ===========================================
-- G1: touch every graded score, the trigger must repair all the wrong grades
declare
v_rows number;
v_bad number;
begin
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

dbms_output.put_line('G1: ' || v_rows || ' rows updated, grade mismatches now: ' || v_bad);
if v_bad = 0 then
dbms_output.put_line('G1 PASS');
else
dbms_output.put_line('G1 FAIL');
end if;
end;
/

-- G12: a new enrollment, then score 87.3 must be stored as 87.5 with grade B
declare
v_id number;
v_score enrollments.score%type;
v_grade enrollments.grade%type;
begin
v_id := enrollment_seq.nextval;
insert into enrollments (enrollment_id, student_id, course_id)
values (v_id, 1010, 103);

update enrollments set score = 87.3 where enrollment_id = v_id;

select score, grade into v_score, v_grade from enrollments where enrollment_id = v_id;
dbms_output.put_line('G12 stored: ' || v_score || ' (' || v_grade || ')');
if v_score = 87.5 and v_grade = 'B' then
dbms_output.put_line('G12 PASS');
else
dbms_output.put_line('G12 FAIL');
end if;
end;
/

-- G13: score 105 must be refused (-20104)
begin
update enrollments set score = 105 where enrollment_id = 5;
dbms_output.put_line('G13 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_invalid_score then
dbms_output.put_line('G13 PASS: ' || sqlerrm);
else
dbms_output.put_line('G13 FAIL: ' || sqlerrm);
end if;
end;
/

-- G14: changing only the grade must be refused (-20105)
begin
update enrollments set grade = 'A' where enrollment_id = 5;
dbms_output.put_line('G14 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_grade_change then
dbms_output.put_line('G14 PASS: ' || sqlerrm);
else
dbms_output.put_line('G14 FAIL: ' || sqlerrm);
end if;
end;
/

rollback;

-- proof: the data is back (75 enrollments, 13 old mismatches)
select (select count(*) from enrollments) as enrollments_now,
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
end)) as mismatches_now
from dual;

-- ===========================================
-- TESTS 2.4: trg_courses_protect (G9, G11, G15)
-- ===========================================
-- G9: course 115 has 3 Active enrollments, so a capacity of 3 must be allowed
declare
v_max courses.max_students%type;
begin
update courses set max_students = 3 where course_id = 115;
select max_students into v_max from courses where course_id = 115;
dbms_output.put_line('G9 PASS: course 115 now has ' || v_max || ' seats');
exception
when others then
dbms_output.put_line('G9 FAIL: ' || sqlerrm);
end;
/

-- G11: a capacity of 2 is lower than the 3 Active enrollments (-20107)
begin
update courses set max_students = 2 where course_id = 115;
dbms_output.put_line('G11 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_capacity_too_low then
dbms_output.put_line('G11 PASS: ' || sqlerrm);
else
dbms_output.put_line('G11 FAIL: ' || sqlerrm);
end if;
end;
/

-- G15: course 101 has enrollments, so it cannot be deleted (-20106)
begin
delete from courses where course_id = 101;
dbms_output.put_line('G15 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_course_in_use then
dbms_output.put_line('G15 PASS: ' || sqlerrm);
else
dbms_output.put_line('G15 FAIL: ' || sqlerrm);
end if;
end;
/

rollback;

-- proof: course 115 is back to 35 seats and no course was deleted
select (select max_students from courses where course_id = 115) as seats_115,
(select count(*) from courses) as courses_now
from dual;