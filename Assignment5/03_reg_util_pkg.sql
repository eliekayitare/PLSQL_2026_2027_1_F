-- ===========================================
-- Package : reg_util_pkg
-- Purpose : shared utility functions
-- Public  : letter_grade, round_score,
--           student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Rules   : R3, R5, R6
-- Author  : Muyango Hirwa Herve | ID: 29276
-- ===========================================

create or replace package reg_util_pkg as
function letter_grade(p_score in number) return varchar2;
function round_score(p_score in number) return number;
function student_name(p_student_id in number) return varchar2;
function student_name(p_first_name in varchar2,
p_last_name in varchar2) return varchar2;
function seats_left(p_course_id in number) return number;
function seats_left(p_course_code in varchar2) return number;
function format_rwf(p_amount in number) return varchar2;
end reg_util_pkg;
/


create or replace package body reg_util_pkg as

-- ===========================================
-- Function: letter_grade
-- Purpose: return the letter grade of a score
-- Parameter: p_score in number
-- Rule: R6
-- ===========================================

function letter_grade(p_score in number) return varchar2
is
begin
return case
when p_score is null then null
when p_score >= reg_constants_pkg.c_grade_a then 'A'
when p_score >= reg_constants_pkg.c_grade_b then 'B'
when p_score >= reg_constants_pkg.c_grade_c then 'C'
when p_score >= reg_constants_pkg.c_grade_d then 'D'
else 'F'
end;
end letter_grade;


-- ===========================================
-- Function: round_score
-- Purpose: round a score to the nearest 0.5
-- Parameter: p_score in number
-- Rule: R5
-- ===========================================

function round_score(p_score in number) return number
is
begin
return round(p_score / reg_constants_pkg.c_round_step)
* reg_constants_pkg.c_round_step;
end round_score;


-- ===========================================
-- Function: student_name (version 1)
-- Purpose: find the student name using the ID
-- Parameter: p_student_id in number
-- Rule: none
-- ===========================================

function student_name(p_student_id in number) return varchar2
is
v_first_name students.first_name%type;
v_last_name students.last_name%type;
begin
select first_name, last_name into v_first_name, v_last_name
from students where student_id = p_student_id;

return student_name(v_first_name, v_last_name);

exception
when no_data_found then
return 'Unknown student';
end student_name;


-- ===========================================
-- Function: student_name (version 2)
-- Purpose: combine names in proper case
-- Parameters: p_first_name, p_last_name
-- Rule: none
-- ===========================================

function student_name(p_first_name in varchar2,
p_last_name in varchar2) return varchar2
is
begin
return initcap(trim(trim(p_first_name) || ' ' ||
trim(p_last_name)));
end student_name;


-- ===========================================
-- Function: seats_left (version 1)
-- Purpose: calculate remaining course seats
-- Parameter: p_course_id in number
-- Rule: R3
-- ===========================================

function seats_left(p_course_id in number) return number
is
v_max_students number;
v_enrolled number;
begin
select max_students into v_max_students
from courses where course_id = p_course_id;

select count(*) into v_enrolled from enrollments
where course_id = p_course_id
and status = reg_constants_pkg.c_enrollment_active;

return v_max_students - v_enrolled;

exception
when no_data_found then
return null;
end seats_left;


-- ===========================================
-- Function: seats_left (version 2)
-- Purpose: find available seats by course code
-- Parameter: p_course_code in varchar2
-- Rule: R3
-- ===========================================

function seats_left(p_course_code in varchar2) return number
is
v_course_id number;
begin
select course_id into v_course_id from courses
where course_code = upper(trim(p_course_code));

return seats_left(v_course_id);

exception
when no_data_found then
return null;
end seats_left;


-- ===========================================
-- Function: format_rwf
-- Purpose: format an amount in Rwandan francs
-- Parameter: p_amount in number
-- Rule: none (supports R10)
-- ===========================================

function format_rwf(p_amount in number) return varchar2
is
begin
return 'RWF ' || to_char(p_amount, 'FM999,999,999,999,990');
end format_rwf;
end reg_util_pkg;
/


-- test all public utility functions

select reg_util_pkg.letter_grade(e.score) as grade,
reg_util_pkg.round_score(e.score) as rounded,
reg_util_pkg.student_name(s.student_id) as name_by_id,
reg_util_pkg.student_name(s.first_name, s.last_name) as full_name,
reg_util_pkg.seats_left(c.course_id) as seats_by_id,
reg_util_pkg.seats_left(c.course_code) as seats_by_code,
reg_util_pkg.format_rwf(c.credits * 150000) as tuition
from students s
join enrollments e on s.student_id = e.student_id
join courses c on e.course_id = c.course_id
where e.enrollment_id = 1;


select object_name, object_type, status from user_objects
where object_name = 'REG_UTIL_PKG';