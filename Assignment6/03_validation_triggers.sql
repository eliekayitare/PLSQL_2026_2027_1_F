-- =====================================================
-- trigger: trg_students_validate
-- purpose: validate student names, email and status
-- table: students
-- timing: before
-- level: row
-- events: insert or update
-- rules: r1
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
set serveroutput on;

create or replace trigger trg_students_validate
before insert or update on students
for each row
begin
:new.first_name := initcap(trim(:new.first_name));
:new.last_name := initcap(trim(:new.last_name));
:new.email := lower(trim(:new.email));
if :new.status is null then
:new.status := 'Active';
end if;
if :new.email is null or not regexp_like(:new.email, '^[^@]+@[^@]+\.[^@.]+$') then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid student email');
end if;
if :new.status not in ('Active', 'Inactive', 'Suspended', 'Graduated') then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid student status');
end if;
end;
/
-- =====================================================
-- trigger: trg_enrollments_before_insert
-- purpose: check student status and gpa
-- table: enrollments
-- timing: before
-- level: row
-- events: insert
-- rules: r2, r3, r11
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
v_status students.status%type;
v_gpa students.gpa%type;
v_course_code courses.course_code%type;
begin
if :new.enrollment_date is null then
:new.enrollment_date := trunc(sysdate);
end if;
if :new.status is null then
:new.status := 'Active';
end if;
select status, gpa into v_status, v_gpa 
from students 
where student_id = :new.student_id;
if v_status <> 'Active' then
trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active, 'Student ID: ' || :new.student_id);
end if;

select course_code 
into v_course_code 
from courses 
where course_id = :new.course_id;
if regexp_like(v_course_code, '5[0-9][0-9]$') and nvl(v_gpa, 0) < 3 then
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'Student ID: ' || :new.student_id);
end if;
end;
/
-- =====================================================
-- trigger: trg_enrollments_score
-- purpose: validate score and calculate grade
-- table: enrollments
-- timing: before
-- level: row
-- events: insert or update of score, grade
-- rules: r5, r6
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
begin
if updating('GRADE') and not updating('SCORE') then
trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change, 'Grade cannot be updated without score');
end if;
if :new.score is not null then
if :new.score < 0 or :new.score > 100 then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score, 'Score must be between 0 and 100');
end if;
:new.score := reg_util_pkg.round_score(:new.score);
:new.grade := reg_util_pkg.letter_grade(:new.score);
else
:new.grade := null;
end if;
end;
/
-- =====================================================
-- trigger: trg_courses_protect
-- purpose: protect course deletion and capacity
-- table: courses
-- timing: before
-- level: row
-- events: delete or update of max_students
-- rules: r9
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
v_count number;
begin
if deleting then
select count(*) into v_count 
from enrollments 
where course_id = :old.course_id;

if v_count > 0 then
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use, 'Course: ' || :old.course_code);
end if;
end if;
if updating('MAX_STUDENTS') then
select count(*) into v_count 
from enrollments 
where course_id = :old.course_id and status = 'Active';
if :new.max_students < v_count then
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low, 'Course: ' || :old.course_code);
end if;
end if;
end;
/
-- =====================================================
-- verifying trigger compilation
-- =====================================================
select trigger_name, table_name, trigger_type, triggering_event, status 
from user_triggers 
where trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT') 
order by trigger_name;
-- verify trigger object status
select object_name, object_type, status 
from user_objects 
where object_type = 'TRIGGER' and object_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT') 
order by object_name;