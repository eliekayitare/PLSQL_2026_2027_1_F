-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules : R6
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================

create or replace function fn_letter_grade(p_score in number) return varchar2 is
begin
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
-- Purpose : Returns a student's full name.
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2; Unknown student if absent.
-- Rules   : None
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace function fn_student_name (p_student_id in students.student_id%TYPE)
return varchar2 is
v_name varchar2(200);
begin
select first_name || ' ' || last_name into v_name
from students where student_id = p_student_id;
return v_name;
exception
when no_data_found then
return 'Unknown student';
end;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : Calculates remaining course capacity.
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER; NULL if course is absent.
-- Rules   : R3
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%TYPE) 
return number is
v_max courses.max_students%TYPE;
v_active number;
begin
select max_students into v_max
from courses where course_id = p_course_id;
select count(*) into v_active
from enrollments
where course_id = p_course_id and status = 'Active';
return v_max - v_active;
exception
when no_data_found then
return null;
end;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, NULL if nothing graded
-- Rules : R7
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace function fn_student_average(p_student_id in students.student_id%TYPE)
return number is
v_avg number;
begin
select round(avg(score), 2)into   v_avg
from enrollments where student_id = p_student_id 
and score IS NOT NULL;   -- AVG over zero rows gives NULL, no exception
return v_avg;
end;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule: STUDENT NOT FOUND, STUDENT NOT ACTIVE,
--           COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- Rules : R1, R2, R3, R4
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace function fn_can_enroll (p_student_id in students.student_id%type,p_course_id  in courses.course_id%type)
return varchar2
is
  v_status students.status%type;
  v_gpa students.gpa%type;
  v_code courses.course_code%type;
  v_count number;
begin
  begin
    select status, gpa into v_status, v_gpa from students
    where student_id = p_student_id;
  exception
    when no_data_found then
      return 'STUDENT NOT FOUND';
  end;
  if nvl(v_status, 'x') <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;
  begin
    select course_code into v_code from courses where course_id = p_course_id;
  exception
  when no_data_found then
      return 'COURSE NOT FOUND';
  end;
select count(*) into v_count
from enrollments
where student_id = p_student_id and course_id = p_course_id;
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
-- ===========================================
-- Proof that each function works inside SQL
-- Name: Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
select course_code, fn_seats_left(course_id) as seats_left from courses;
select student_id, fn_student_name(student_id) as name,
fn_student_average(student_id) as avg_score
from   students;

select enrollment_id, score, fn_letter_grade(score) as letter
from enrollments;

select s.student_id, c.course_id, fn_can_enroll(s.student_id, c.course_id) as verdict
from students s cross join courses c
where s.student_id in (1001, 1010, 1016, 1049)
and c.course_id  in (101, 103, 110);