-- ===========================================================
-- Assignment 4: AUCA Registrar Module
-- Phase 1: Helper functions
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- None of these functions changes data (no insert, update, delete, commit or rollback)
-- ===========================================================
set serveroutput on
set linesize 200
set pagesize 100
column student_name   format a20
column course_code    format a11
column letter_grade   format a12
column can_enroll_110 format a20

-- ===========================================================
-- FUNCTION 1: fn_letter_grade (rule R6)
-- ===========================================================
-- a case expression turns the score into a letter; a null score gives null
create or replace function fn_letter_grade (p_score in number)
return varchar2 is
begin
  return case
           when p_score is null then null
           when p_score >= 90 then 'A'
           when p_score >= 80 then 'B'
           when p_score >= 70 then 'C'
           when p_score >= 60 then 'D'
           else 'F'
         end;
end fn_letter_grade;
/

-- ===========================================================
-- FUNCTION 2: fn_student_name
-- ===========================================================
-- select into one student; if the id does not exist the no_data_found handler gives the default text
create or replace function fn_student_name (p_student_id in number)
return varchar2 is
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
end fn_student_name;
/

-- ===========================================================
-- FUNCTION 3: fn_seats_left
-- ===========================================================
-- max_students minus the Active enrollments; a course that does not exist gives null
create or replace function fn_seats_left (p_course_id in number)
return number is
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
  and status = 'Active';

  return v_max - v_active;
exception
  when no_data_found then
    return null;
end fn_seats_left;
/

-- ===========================================================
-- FUNCTION 4: fn_student_average
-- ===========================================================
-- avg ignores empty scores; if nothing is graded the average is null
create or replace function fn_student_average (p_student_id in number)
return number is
  v_avg number;
begin
  select round(avg(score), 2)
  into v_avg
  from enrollments
  where student_id = p_student_id
  and score is not null;
  return v_avg;
end fn_student_average;
/

-- ===========================================================
-- FUNCTION 5: fn_can_enroll (rules R1 to R4)
-- ===========================================================
-- the checks run in the order of the task and the first one that fails is returned
-- it returns varchar2 (not boolean) so it can also be used inside a select
-- the number in the course code tells the level: CS501 has first digit 5, so it is a 500-level course
create or replace function fn_can_enroll (p_student_id in number, p_course_id in number)
return varchar2 is
  v_status      students.status%type;
  v_gpa         students.gpa%type;
  v_course_code courses.course_code%type;
  v_count       number;
begin
  begin
    select status, gpa
    into v_status, v_gpa
    from students
    where student_id = p_student_id;
  exception
    when no_data_found then
      return 'STUDENT NOT FOUND';
  end;

  if v_status is null or v_status <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;

  begin
    select course_code
    into v_course_code
    from courses
    where course_id = p_course_id;
  exception
    when no_data_found then
      return 'COURSE NOT FOUND';
  end;

  select count(*)
  into v_count
  from enrollments
  where student_id = p_student_id
  and course_id = p_course_id;

  if v_count > 0 then
    return 'ALREADY ENROLLED';
  end if;

  if fn_seats_left(p_course_id) <= 0 then
    return 'COURSE FULL';
  end if;

  if substr(regexp_substr(v_course_code, '[0-9]+'), 1, 1) = '5'
     and nvl(v_gpa, 0) < 3.0 then
    return 'GPA TOO LOW';
  end if;

  return 'OK';
end fn_can_enroll;
/

-- ===========================================================
-- PROOF: one select that calls all five functions on real rows
-- ===========================================================
-- can_enroll_110 asks if each student could join course 110 (a 500-level course)
select e.enrollment_id,
       fn_student_name(e.student_id) as student_name,
       c.course_code,
       e.score,
       fn_letter_grade(e.score) as letter_grade,
       fn_seats_left(e.course_id) as seats_left,
       fn_student_average(e.student_id) as student_avg,
       fn_can_enroll(e.student_id, 110) as can_enroll_110
from enrollments e
join courses c on c.course_id = e.course_id
where e.enrollment_id <= 10
order by e.enrollment_id;
