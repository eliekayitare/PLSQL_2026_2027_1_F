-- Run after 02_reg_constants_pkg.sql
set serveroutput on size unlimited

-- ===========================================
-- PACKAGE : reg_util_pkg (specification)
-- Purpose : shared functions used by the other packages and by SQL
-- Public : letter_grade, round_score, student_name (2 versions), seats_left (2 versions), format_rwf
-- Rules : R3, R5, R6
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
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

-- ===========================================
-- PACKAGE BODY : reg_util_pkg
-- Purpose : implementation of the shared functions (none of them changes data)
-- Rules : R3, R5, R6
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
-- How Oracle knows which version to run: when the call is compiled, Oracle looks at the number, the order and the
-- datatype family of the arguments. student_name(1010) has one NUMBER so it picks version 1, student_name('Amy', 'Lee')
-- has two VARCHAR2 so it picks version 2. seats_left(103) takes the NUMBER version and seats_left('CS202') the
-- VARCHAR2 version. The parameter names and the return type are not used for the choice, so two versions that both
-- take a single NUMBER would look identical to the compiler and could not be told apart.
create or replace package body reg_util_pkg is

  -- letter_grade: score -> letter (R6). Params: p_score IN. Returns NULL for a NULL score.
  function letter_grade (p_score in number) return varchar2 is
  begin
    -- a NULL score has no grade (without this check the case below would give F)
    if p_score is null then
      return null;
    end if;
    return case
      when p_score >= reg_constants_pkg.c_grade_a_min then 'A'
      when p_score >= reg_constants_pkg.c_grade_b_min then 'B'
      when p_score >= reg_constants_pkg.c_grade_c_min then 'C'
      when p_score >= reg_constants_pkg.c_grade_d_min then 'D'
      else 'F'
    end;
  end letter_grade;

  -- round_score: rounds to the nearest rounding step, 0.5 (R5). Params: p_score IN.
  function round_score (p_score in number) return number is
  begin
    if p_score is null then
      return null;
    end if;
    return round(p_score / reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
  end round_score;

  -- student_name (version 1): name from the STUDENTS table. Params: p_student_id IN.
  function student_name (p_student_id in number) return varchar2 is
    v_name varchar2(100);
  begin
    select first_name || ' ' || last_name into v_name
    from students
    where student_id = p_student_id;
    return v_name;
  exception
    when no_data_found then
      return 'Unknown student';
  end student_name;

  -- student_name (version 2): name built from two parts, trimmed and in proper case. Params: p_first_name, p_last_name IN.
  function student_name (p_first_name in varchar2, p_last_name in varchar2) return varchar2 is
  begin
    return initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name));
  end student_name;

  -- seats_left (version 1): max_students minus Active enrollments (R3). Params: p_course_id IN. NULL if no such course.
  function seats_left (p_course_id in number) return number is
    v_max    courses.max_students%type;
    v_active number;
  begin
    select max_students into v_max
    from courses
    where course_id = p_course_id;

    select count(*) into v_active
    from enrollments
    where course_id = p_course_id
    and status = reg_constants_pkg.c_enrollment_active;

    return v_max - v_active;
  exception
    when no_data_found then
      return null;
  end seats_left;

  -- seats_left (version 2): same, found by course code. Params: p_course_code IN. Calls version 1, no repeated logic.
  function seats_left (p_course_code in varchar2) return number is
    v_course_id courses.course_id%type;
  begin
    select course_id into v_course_id
    from courses
    where course_code = p_course_code;
    return seats_left(v_course_id);
  exception
    when no_data_found then
      return null;
  end seats_left;

  -- format_rwf: 1500000 -> 'RWF 1,500,000'. Params: p_amount IN.
  function format_rwf (p_amount in number) return varchar2 is
  begin
    return 'RWF ' || to_char(nvl(p_amount, 0), 'FM999,999,999,990');
  end format_rwf;

end reg_util_pkg;
/

-- ===========================================
-- TASK 2.1 TEST: every function called from one SELECT on real rows
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select e.enrollment_id,
reg_util_pkg.student_name(s.student_id) as name_v1,
reg_util_pkg.student_name(s.first_name, s.last_name) as name_v2,
e.score,
reg_util_pkg.round_score(e.score) as rounded_score,
reg_util_pkg.letter_grade(e.score) as letter,
reg_util_pkg.seats_left(c.course_id) as seats_by_id,
reg_util_pkg.seats_left(c.course_code) as seats_by_code,
reg_util_pkg.format_rwf(c.max_students * 50000) as demo_amount
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
order by e.enrollment_id
fetch first 8 rows only;
-- All seven functions (both versions of the two overloaded ones) run inside one select, which only works because none of them changes data. The amount passed to format_rwf is just a demo number made from max_students.
