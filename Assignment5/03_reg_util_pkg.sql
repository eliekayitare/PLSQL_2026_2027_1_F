-- =====================================================================
-- assignment 5 - registrar module 2.0
-- script  : 03_reg_util_pkg.sql                  (phase 2)
-- =====================================================================

-- ===========================================
-- package : reg_util_pkg
-- purpose : shared read-only functions, all callable from sql
-- public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- rules   : r3, r5, r6, r10
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace package reg_util_pkg is

function letter_grade (p_score in number) return varchar2;

function round_score  (p_score in number) return number;

function student_name (p_student_id in number) return varchar2;

function student_name (p_first_name in varchar2,
p_last_name  in varchar2) return varchar2;

function seats_left   (p_course_id in number) return number;

function seats_left   (p_course_code in varchar2) return number;

function format_rwf   (p_amount in number) return varchar2;

-- how oracle chooses an overloaded version:
--   at compile time oracle compares the number, order and data type
--   family of the actual arguments with each version's formal parameters.
--   student_name(1001) matches the number version; student_name('ann','lee')
--   matches the two-varchar2 version. seats_left(103) -> number version,
--   seats_left('cs202') -> varchar2 version.
--   two versions that both take one number parameter would have identical
--   signatures (only the parameter name would differ), so a call such as
--   seats_left(103) would be ambiguous: the package either fails to compile
--   or the call raises pls-00307 "too many declarations of ... match this call".

end reg_util_pkg;
/

create or replace package body reg_util_pkg is

-- -------------------------------------------
-- letter_grade : score -> a..f (r6); null for null
-- -------------------------------------------
function letter_grade (p_score in number) return varchar2 is
begin
return case
when p_score is null                              then null
when p_score >= reg_constants_pkg.c_grade_a_min   then reg_constants_pkg.c_grade_a
when p_score >= reg_constants_pkg.c_grade_b_min   then reg_constants_pkg.c_grade_b
when p_score >= reg_constants_pkg.c_grade_c_min   then reg_constants_pkg.c_grade_c
when p_score >= reg_constants_pkg.c_grade_d_min   then reg_constants_pkg.c_grade_d
else reg_constants_pkg.c_grade_f
end;
end letter_grade;

-- -------------------------------------------
-- round_score : nearest 0.5 (r5), e.g. 87.3 -> 87.5, 91.2 -> 91
-- -------------------------------------------
function round_score (p_score in number) return number is
begin
if p_score is null then
return null;
end if;
return round(p_score / reg_constants_pkg.c_round_step)
* reg_constants_pkg.c_round_step;
end round_score;

-- -------------------------------------------
-- student_name v1 : by id, 'unknown student' if not found
-- -------------------------------------------
function student_name (p_student_id in number) return varchar2 is
v_first students.first_name%type;
v_last  students.last_name%type;
begin
select first_name, last_name
into v_first, v_last
from students
where student_id = p_student_id;

return student_name(v_first, v_last);   -- reuse version 2
exception
when no_data_found then
return 'Unknown student';
end student_name;

-- -------------------------------------------
-- student_name v2 : from the two parts, trimmed, proper case
-- -------------------------------------------
function student_name (p_first_name in varchar2,
p_last_name  in varchar2) return varchar2 is
begin
return trim(initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name)));
end student_name;

-- -------------------------------------------
-- seats_left v1 : max_students - active enrollments (r3);
--                 null if the course does not exist
-- -------------------------------------------
function seats_left (p_course_id in number) return number is
v_max    courses.max_students%type;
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
and status    = reg_constants_pkg.c_status_active;

return v_max - v_active;
exception
when no_data_found then
return null;
end seats_left;

-- -------------------------------------------
-- seats_left v2 : by course code, calls version 1
-- -------------------------------------------
function seats_left (p_course_code in varchar2) return number is
v_course_id courses.course_id%type;
begin
select course_id
into v_course_id
from courses
where upper(course_code) = upper(trim(p_course_code));

return seats_left(v_course_id);
exception
when no_data_found then
return null;
end seats_left;

-- -------------------------------------------
-- format_rwf : 1500000 -> 'rwf 1,500,000'
-- -------------------------------------------
function format_rwf (p_amount in number) return varchar2 is
begin
if p_amount is null then
return null;
end if;
return reg_constants_pkg.c_currency || ' '
|| to_char(p_amount, 'FM999,999,999,990');
end format_rwf;

end reg_util_pkg;
/

-- ---------------------------------------------------------------------
-- proof that every function works inside sql (one query on real rows)
-- ---------------------------------------------------------------------
select e.enrollment_id,
reg_util_pkg.student_name(e.student_id)              as name_by_id,
reg_util_pkg.student_name(s.first_name, s.last_name) as name_by_parts,
c.course_code,
reg_util_pkg.seats_left(c.course_id)                 as seats_by_id,
reg_util_pkg.seats_left(c.course_code)               as seats_by_code,
e.score,
reg_util_pkg.round_score(e.score)                    as rounded,
reg_util_pkg.letter_grade(e.score)                   as grade,
reg_util_pkg.format_rwf(c.credits * 150000)          as course_fee
-- (a package constant cannot be referenced directly in plain sql,
--  only functions can, so the rate is written out in this test query)
from enrollments e
join students s on s.student_id = e.student_id
join courses  c on c.course_id  = e.course_id
order by e.enrollment_id
fetch first 10 rows only;