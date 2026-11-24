-- ==========================================
-- package:reg_util_pkg
-- purpose : shared functions used by the other packages and by plain sql;
-- none of them changes data
-- author:Musabwa Kagisha Jemuel
-- Id:20251SEN172
-- ==========================================
create or replace package reg_util_pkg as

  function letter_grade(p_score in number) return varchar2 deterministic;

  function round_score(p_score in number) return number deterministic;

  function student_name(p_student_id in number) return varchar2;

  function student_name(p_first_name in varchar2,
                        p_last_name  in varchar2) return varchar2 deterministic;

  function seats_left(p_course_id in number) return number;

  function seats_left(p_course_code in varchar2) return number;

  function format_rwf(p_amount in number) return varchar2 deterministic;

end reg_util_pkg;
/
show errors package reg_util_pkg

create or replace package body reg_util_pkg as

  c_unknown_student constant varchar2(20) := 'Unknown student';

  -- ------------------------------------------------------------
  -- function:letter_grade
  -- purpose:converts a score into its letter grade
  -- rules:r6
  -- ------------------------------------------------------------
  function letter_grade(p_score in number) return varchar2 deterministic is
  begin
    return case
             when p_score is null                            then null
             when p_score >= reg_constants_pkg.c_grade_a_min then 'A'
             when p_score >= reg_constants_pkg.c_grade_b_min then 'B'
             when p_score >= reg_constants_pkg.c_grade_c_min then 'C'
             when p_score >= reg_constants_pkg.c_grade_d_min then 'D'
             else 'F'
           end;
  end letter_grade;

  -- ------------------------------------------------------------
  -- function:round_score
  -- purpose:rounds a score to the nearest step (0.5)
  -- rules:r5
  -- ------------------------------------------------------------
  function round_score(p_score in number) return number deterministic is
  begin
    return round(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  end round_score;

  -- ------------------------------------------------------------
  -- function:student_name
  -- purpose:returns first and last name of a student found by id
  -- rules:returns 'Unknown student' when the id does not exist
  -- ------------------------------------------------------------
  function student_name(p_student_id in number) return varchar2 is
    v_name varchar2(200);
  begin
    select first_name || ' ' || last_name
    into   v_name
    from   students
    where  student_id = p_student_id;

    return v_name;
  exception
    when no_data_found then
      return c_unknown_student;
  end student_name;

  -- ------------------------------------------------------------
  -- function:student_name (version 2)
  -- purpose:builds the same name from the two parts
  -- rules:both parts are trimmed and written in proper case
  -- ------------------------------------------------------------
  function student_name(p_first_name in varchar2,
                        p_last_name  in varchar2) return varchar2 deterministic is
  begin
    return initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name));
  end student_name;

  -- ------------------------------------------------------------
  -- function:seats_left (version 1)
  -- purpose:free seats of a course found by id
  -- rules:r3
  -- ------------------------------------------------------------
  function seats_left(p_course_id in number) return number is
    v_seats number;
  begin
    select c.max_students
           - (select count(*)
              from   enrollments e
              where  e.course_id = c.course_id
              and    e.status    = reg_constants_pkg.c_enroll_active)
    into   v_seats
    from   courses c
    where  c.course_id = p_course_id;

    return v_seats;
  exception
    when no_data_found then
      return null;
  end seats_left;

  -- ------------------------------------------------------------
  -- function:seats_left
  -- purpose:free seats of a course found by its code
  -- rules:r3
  -- ------------------------------------------------------------
  function seats_left(p_course_code in varchar2) return number is
    v_course_id courses.course_id%type;
  begin
    select course_id
    into   v_course_id
    from   courses
    where  upper(course_code) = upper(trim(p_course_code));

    return seats_left(v_course_id);
  exception
    when no_data_found then
      return null;
  end seats_left;

  -- ------------------------------------------------------------
  -- function:format_rwf
  -- purpose:writes an amount as text, for example 'RWF 1,500,000'
  -- rules:r10
  -- ------------------------------------------------------------
  function format_rwf(p_amount in number) return varchar2 deterministic is
  begin
    return 'RWF ' || to_char(round(p_amount), 'fm999,999,999,999,990');
  end format_rwf;

end reg_util_pkg;
/
show errors package body reg_util_pkg

column full_name format a22
column built_name format a22
select e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)                   as full_name,
       reg_util_pkg.student_name(s.first_name, s.last_name)      as built_name,
       e.score,
       reg_util_pkg.round_score(e.score)                         as rounded_score,
       reg_util_pkg.letter_grade(e.score)                        as letter,
       c.course_code,
       reg_util_pkg.seats_left(c.course_id)                      as seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                    as seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)               as course_fee
from   enrollments e
       join students s on s.student_id = e.student_id
       join courses c  on c.course_id  = e.course_id
where  rownum <= 10
order  by e.enrollment_id;
