set serveroutput on

-- ===========================================
-- function: fn_letter_grade
-- purpose : converts a score to a letter grade
-- params  : p_score in number
-- returns : varchar2 (a-f), or null when p_score is null
-- rules   : r6
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace function fn_letter_grade (p_score in number)
return varchar2 is
begin
  if p_score is null then
    return null;
  end if;
  return case when p_score >= 90 then 'A'
              when p_score >= 80 then 'B'
              when p_score >= 70 then 'C'
              when p_score >= 60 then 'D'
              else 'F' end;
end fn_letter_grade;
/

-- ===========================================
-- function: fn_student_name
-- purpose : returns first and last name of a student
-- params  : p_student_id in students.student_id%type
-- returns : varchar2 name, or 'Unknown student' if the id does not exist
-- rules   : none (read-only)
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace function fn_student_name (p_student_id in students.student_id%type)
return varchar2 is
  v_name varchar2(120);
begin
  select first_name || ' ' || last_name into v_name
  from   students where student_id = p_student_id;
  return v_name;
exception
  when no_data_found then return 'Unknown student';
end fn_student_name;
/

-- ===========================================
-- function: fn_seats_left
-- purpose : seats still free in a course
-- params  : p_course_id in courses.course_id%type
-- returns : number (max_students - active enrollments), null if course not found
-- rules   : r3 (supports it)
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%type)
return number is
  v_max   courses.max_students%type;
  v_taken number;
begin
  select max_students into v_max from courses where course_id = p_course_id;
  select count(*) into v_taken from enrollments
  where  course_id = p_course_id and status = 'Active';
  return v_max - v_taken;
exception
  when no_data_found then return null;
end fn_seats_left;
/

-- ===========================================
-- function: fn_student_average
-- purpose : average of a student's graded scores
-- params  : p_student_id in students.student_id%type
-- returns : number (2 decimals), null if nothing is graded
-- rules   : r7 (supports it)
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace function fn_student_average (p_student_id in students.student_id%type)
return number is
  v_avg number;
begin
  select round(avg(score), 2) into v_avg
  from   enrollments
  where  student_id = p_student_id and score is not null;
  return v_avg;
end fn_student_average;
/

-- ===========================================
-- function: fn_can_enroll
-- purpose : tells whether a student may enroll in a course
-- params  : p_student_id in students.student_id%type
--           p_course_id  in courses.course_id%type
-- returns : varchar2: 'OK' or the first failing rule:
--           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
--           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- rules   : r1, r2, r3, r4
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace function fn_can_enroll (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type
) return varchar2 is
  v_status students.status%type;
  v_gpa    students.gpa%type;
  v_code   courses.course_code%type;
  v_count  number;
begin
  begin
    select status, gpa into v_status, v_gpa from students where student_id = p_student_id;
  exception when no_data_found then
    return 'STUDENT NOT FOUND';
  end;

  if v_status is null or v_status <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;

  begin
    select course_code into v_code from courses where course_id = p_course_id;
  exception when no_data_found then
    return 'COURSE NOT FOUND';
  end;

  select count(*) into v_count from enrollments
  where  student_id = p_student_id and course_id = p_course_id;
  if v_count > 0 then
    return 'ALREADY ENROLLED';
  end if;

  if fn_seats_left(p_course_id) <= 0 then
    return 'COURSE FULL';
  end if;

  if regexp_substr(v_code, '[0-9]') = '5' and nvl(v_gpa, 0) < 3.0 then
    return 'GPA TOO LOW';
  end if;

  return 'OK';
end fn_can_enroll;
/

-- proof that all five functions work inside sql
select course_code, fn_seats_left(course_id) as seats_left from courses;

select enrollment_id, score, fn_letter_grade(score) as computed_grade, grade
from   enrollments;

select student_id, fn_student_name(student_id) as student_name from students;

select student_id, fn_student_average(student_id) as avg_score from students;

select fn_student_name(9999) as unknown_student, fn_seats_left(999) as missing_course from dual;

select s.student_id, c.course_code, fn_can_enroll(s.student_id, c.course_id) as verdict
from   students s cross join courses c
where  s.student_id in (1001, 1016, 1049) and c.course_id in (101, 110, 115);