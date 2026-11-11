set serveroutput on size unlimited
 
-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules : R6
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace function fn_letter_grade (p_score in number)
return varchar2
is
begin
  -- a null score has no grade, and a case with no null branch would fall into else and give F
  if p_score is null then
    return null;
  end if;
  return case
    when p_score >= 90 then 'A'
    when p_score >= 80 then 'B'
    when p_score >= 70 then 'C'
    when p_score >= 60 then 'D'
    else 'F'
  end;
end fn_letter_grade;
/
 
-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns a student's first and last name
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 full name, or 'Unknown student' if the ID does not exist
-- Rules : none (lookup only)
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace function fn_student_name (p_student_id in students.student_id%type)
return varchar2
is
  v_name varchar2(100);
begin
  select first_name || ' ' || last_name into v_name
  from students
  where student_id = p_student_id;
  return v_name;
exception
  when no_data_found then
    return 'Unknown student';
end fn_student_name;
/
 
-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments), NULL if the course does not exist
-- Rules : R3
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%type)
return number
is
  v_max    courses.max_students%type;
  v_active number;
begin
  select max_students into v_max
  from courses
  where course_id = p_course_id;
 
  select count(*) into v_active
  from enrollments
  where course_id = p_course_id and status = 'Active';
 
  return v_max - v_active;
exception
  when no_data_found then
    return null;
end fn_seats_left;
/
 
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, NULL if nothing is graded
-- Rules : R7 (input to the GPA formula)
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace function fn_student_average (p_student_id in students.student_id%type)
return number
is
  v_avg number;
begin
  -- avg() ignores nulls and returns null when no row has a score, which is exactly what we want
  select round(avg(score), 2) into v_avg
  from enrollments
  where student_id = p_student_id and score is not null;
  return v_avg;
end fn_student_average;
/
 
-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule: STUDENT NOT FOUND, STUDENT NOT ACTIVE,
--           COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- Rules : R1, R2, R3, R4
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace function fn_can_enroll (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type
) return varchar2
is
  v_status   students.status%type;
  v_gpa      students.gpa%type;
  v_code     courses.course_code%type;
  v_existing number;
begin
  -- 1. student must exist
  begin
    select status, gpa into v_status, v_gpa
    from students
    where student_id = p_student_id;
  exception
    when no_data_found then
      return 'STUDENT NOT FOUND';
  end;
 
  -- 2. R1: only Active students
  if nvl(v_status, 'x') <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;
 
  -- 3. course must exist
  begin
    select course_code into v_code
    from courses
    where course_id = p_course_id;
  exception
    when no_data_found then
      return 'COURSE NOT FOUND';
  end;
 
  -- 4. R2: no second enrollment in the same course
  select count(*) into v_existing
  from enrollments
  where student_id = p_student_id and course_id = p_course_id;
  if v_existing > 0 then
    return 'ALREADY ENROLLED';
  end if;
 
  -- 5. R3: reuse fn_seats_left instead of repeating the count
  if fn_seats_left(p_course_id) <= 0 then
    return 'COURSE FULL';
  end if;
 
  -- 6. R4: 500-level courses need a GPA of 3.0 (first digit of the number in the course code is 5)
  if regexp_substr(v_code, '[0-9]') = '5' and nvl(v_gpa, 0) < 3.0 then
    return 'GPA TOO LOW';
  end if;
 
  return 'OK';
end fn_can_enroll;
/
 
-- ===========================================
-- TASK 1.6: Calling every function from one SELECT
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select s.student_id,
fn_student_name(s.student_id) as student_name,
fn_student_average(s.student_id) as avg_score,
fn_letter_grade(fn_student_average(s.student_id)) as letter_grade,
c.course_code,
fn_seats_left(c.course_id) as seats_left,
fn_can_enroll(s.student_id, c.course_id) as can_enroll
from students s
cross join courses c
where s.student_id in (1001, 1010, 1016, 1049)
and c.course_id in (101, 103, 110, 115)
order by s.student_id, c.course_code;
-- All five functions are called on real rows in one statement, which only works because none of them changes data.