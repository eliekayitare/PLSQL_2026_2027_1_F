-- =====================================================================
-- assignment 6 - triggers
-- script  : 03_validation_triggers.sql           (phase 2)
-- purpose : row-level before triggers that clean and validate data
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
begin
-- clean the names and the e-mail
:new.first_name := initcap(trim(:new.first_name));
:new.last_name := initcap(trim(:new.last_name));
:new.email := lower(trim(:new.email));

-- a missing status becomes 'Active'
if :new.status is null then
:new.status := trg_support_pkg.c_status_active;
end if;

-- e-mail must contain '@' and a '.' after it
if :new.email is not null
and (instr(:new.email, '@') = 0
or instr(:new.email, '.', instr(:new.email, '@')) = 0) then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
'e-mail ''' || :new.email || ''' is not valid');
end if;

-- status must be one of the four allowed values
if :new.status not in (trg_support_pkg.c_status_active,
trg_support_pkg.c_status_inactive,
trg_support_pkg.c_status_suspended,
trg_support_pkg.c_status_graduated) then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
'status ''' || :new.status || ''' is not allowed');
end if;
end;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- note    : reads students and courses only, never enrollments, so there
-- is no mutating-table error. unknown students or courses are
-- left to the foreign keys.
-- ===========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
v_status students.status%type;
v_gpa students.gpa%type;
v_course_code courses.course_code%type;
begin
-- r2: default values
if :new.enrollment_id is null then
:new.enrollment_id := enrollment_seq.nextval;
end if;
if :new.enrollment_date is null then
:new.enrollment_date := trunc(sysdate);
end if;
if :new.status is null then
:new.status := trg_support_pkg.c_status_active;
end if;

-- look up the student and the course
begin
select status, gpa into v_status, v_gpa
from students
where student_id = :new.student_id;

select course_code into v_course_code
from courses
where course_id = :new.course_id;
exception
when no_data_found then
return; -- the foreign key will reject the row
end;

-- r3: only active students
if nvl(v_status, '-') <> trg_support_pkg.c_status_active then
trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
'student ' || :new.student_id || ' is ' || nvl(v_status, 'without status'));
end if;

-- r11: 500-level courses need a gpa of at least 3.0
if regexp_substr(v_course_code, '[0-9]') = reg_constants_pkg.c_level_500_digit
and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 then
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
'student ' || :new.student_id || ' has gpa ' || nvl(to_char(v_gpa), 'none')
|| ', ' || v_course_code || ' needs ' || reg_constants_pkg.c_min_gpa_500);
end if;
end;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- note    : follows trg_enrollments_before_insert, so on an insert the
-- defaults are filled in first and the score is checked second.
-- ===========================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
follows trg_enrollments_before_insert
begin
-- r6: the grade may not be changed on its own
if updating('GRADE') and not updating('SCORE') then
trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
'enrollment ' || :old.enrollment_id || ' grade '
|| nvl(:old.grade, 'NULL') || ' -> ' || nvl(:new.grade, 'NULL'));
end if;

-- r5: score between 0 and 100
if :new.score is not null
and (:new.score < reg_constants_pkg.c_score_min
or :new.score > reg_constants_pkg.c_score_max) then
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
'score ' || :new.score || ' is outside ' || reg_constants_pkg.c_score_min
|| ' to ' || reg_constants_pkg.c_score_max);
end if;

-- r5 / r6: round the score and always derive the grade from it
-- (letter_grade returns null for a null score)
:new.score := reg_util_pkg.round_score(:new.score);
:new.grade := reg_util_pkg.letter_grade(:new.score);
end;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- note    : the trigger is on courses and only reads enrollments, so
-- there is no mutating-table error.
-- ===========================================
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
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
:old.course_code || ' has ' || v_count || ' enrollments');
end if;

elsif updating then
select count(*) into v_count
from enrollments
where course_id = :old.course_id
and status = trg_support_pkg.c_status_active;

if :new.max_students < v_count then
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
:old.course_code || ' has ' || v_count || ' active enrollments, max_students '
|| :new.max_students || ' is too low');
end if;
end if;
end;
/

-- check that all four triggers compiled
select trigger_name, table_name, status
from user_triggers
where trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
order by trigger_name;

select object_name, status
from user_objects
where object_type = 'TRIGGER'
order by object_name;