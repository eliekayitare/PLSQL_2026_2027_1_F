-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared functions used by the other packages
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
set serveroutput on
set linesize 220
set pagesize 100
column name_by_id format a16
column name_by_parts format a16
column grade format a6
column credits_tuition format a16

-- specification: the public list
create or replace package reg_util_pkg is
function letter_grade (p_score in number) return varchar2;
function round_score (p_score in number) return number;
function student_name (p_student_id in number) return varchar2;
function student_name (p_first_name in varchar2, p_last_name in varchar2) return varchar2;
function seats_left (p_course_id in number) return number;
function seats_left (p_course_code in varchar2) return number;
function format_rwf (p_amount in number) return varchar2;
end reg_util_pkg;
/

-- body: the code of the functions
create or replace package body reg_util_pkg is

-- ===========================================
-- letter_grade
-- Purpose : turns a score into a letter
-- Parameter: p_score, the score (can be null)
-- Rule    : R6
-- ===========================================
function letter_grade (p_score in number) return varchar2 is
begin
return case
when p_score is null then null
when p_score >= reg_constants_pkg.c_grade_a_min then 'A'
when p_score >= reg_constants_pkg.c_grade_b_min then 'B'
when p_score >= reg_constants_pkg.c_grade_c_min then 'C'
when p_score >= reg_constants_pkg.c_grade_d_min then 'D'
else 'F'
end;
end letter_grade;

-- ===========================================
-- round_score
-- Purpose : rounds a score to the nearest step (0.5)
-- Parameter: p_score, the score
-- Rule    : R5
-- ===========================================
function round_score (p_score in number) return number is
begin
return round(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
end round_score;

-- ===========================================
-- student_name (version 1, by student id)
-- Purpose : first and last name of a student
-- Parameter: p_student_id, the student id
-- Rule    : gives 'Unknown student' when the id does not exist
-- ===========================================
function student_name (p_student_id in number) return varchar2 is
v_name varchar2(100);
begin
select first_name || ' ' || last_name
into v_name
from students
where student_id = p_student_id;
return v_name;
exception
when no_data_found then
return 'Unknown student';
end student_name;

-- ===========================================
-- student_name (version 2, by first and last name)
-- Purpose : builds the name from two parts, trimmed and in proper case
-- Parameters: p_first_name, p_last_name
-- ===========================================
function student_name (p_first_name in varchar2, p_last_name in varchar2) return varchar2 is
begin
return initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name));
end student_name;

-- ===========================================
-- seats_left (version 1, by course id)
-- Purpose : max_students minus the Active enrollments
-- Parameter: p_course_id, the course id
-- Rules   : R3, null when the course does not exist
-- ===========================================
function seats_left (p_course_id in number) return number is
v_max courses.max_students%type;
v_active number;
begin
select max_students
into v_max
from courses
where course_id = p_course_id;

select count(*)
into v_active
from enrollments
where course_id = p_course_id
and status = reg_constants_pkg.c_enrollment_active;

return v_max - v_active;
exception
when no_data_found then
return null;
end seats_left;

-- ===========================================
-- seats_left (version 2, by course code)
-- Purpose : the same result, found with the course code
-- Parameter: p_course_code, for example 'CS202'
-- Rule    : it calls version 1, the calculation is not repeated
-- ===========================================
function seats_left (p_course_code in varchar2) return number is
v_course_id courses.course_id%type;
begin
select course_id
into v_course_id
from courses
where course_code = p_course_code;
return seats_left(v_course_id);
exception
when no_data_found then
return null;
end seats_left;

-- ===========================================
-- format_rwf
-- Purpose : shows an amount as text, for example 'RWF 1,500,000'
-- Parameter: p_amount, the amount
-- ===========================================
function format_rwf (p_amount in number) return varchar2 is
begin
return 'RWF ' || to_char(p_amount, 'FM999,999,999,999,990');
end format_rwf;

-- how Oracle knows which version to run:
-- Oracle looks at the number and the data types of the values in the call
-- student_name(1001) has one NUMBER, so version 1 runs
-- student_name('alice', 'johnson') has two VARCHAR2, so version 2 runs
-- if two versions both had one NUMBER parameter, a call like seats_left(103)
-- would fit both of them and Oracle could not choose, because only the parameter
-- names would be different and the data types would be the same

end reg_util_pkg;
/

-- ===========================================
-- PROOF: one select that calls every function on real rows
-- ===========================================
-- 0.3 is added to the score in one column only, so the rounding can be seen
select e.enrollment_id,
e.score,
reg_util_pkg.letter_grade(e.score) as grade,
reg_util_pkg.round_score(e.score + 0.3) as rounded_plus_03,
reg_util_pkg.student_name(e.student_id) as name_by_id,
reg_util_pkg.student_name(s.first_name, s.last_name) as name_by_parts,
reg_util_pkg.seats_left(e.course_id) as seats_by_id,
reg_util_pkg.seats_left(c.course_code) as seats_by_code,
reg_util_pkg.format_rwf(c.credits * 150000) as credits_tuition
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where e.enrollment_id <= 10
order by e.enrollment_id;