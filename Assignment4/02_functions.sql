set serveroutput on;
set verify off;

/*NAMES SEZERANO PACIFIC
  ID: 29732
  PL/SQL ASSIGNMENT 4
  */
  
  --- Phase 1 to create a functions 
  -- convert a students numeric score into a letter grade 
  -- fn_letter_grade
  
  create or replace function fn_letter_grade (p_score in number) return varchar2 is
  
  begin 
  if p_score is null then 
  return null;
  elsif p_score >= 90 then 
  return 'A';
  elsif p_score >=80 then 
  return 'B';
  elsif p_score >= 70 then 
  return 'C';
  elsif p_score >= 60 then 
  return 'D';
  else 
  return 'F';
  end if;
  end;
  /
  --- execution 
  select fn_letter_grade (95) as grade_95, fn_letter_grade (85) as grade_85,
  fn_letter_grade (75) as grade_75, fn_letter_grade (65) as grade_65,
  fn_letter_grade (45) as grade_45 from dual;
  
  -- check compilation 
  show errors function fn_latter_grade;
  
  -- function to return the students names
  -- fn_student_name
  
  create or replace function fn_student_name (p_student_id in students.student_id%type) return varchar2 is
  
  v_name varchar (500);
  
  begin 
  select first_name ||'   '|| last_name into v_name from students where student_id = p_student_id;
  return v_name;
  
  exception 
  when no_data_found then 
  return 'unknown student';
  end; 
  /
  -- testing
  begin 
  dbms_output.put_line(fn_student_name(4));
  end;
  /
  
  show errors function fn_student_name;
  
  -- function to calculate the number of available seat saet in course
  -- fn_seats_left
  
  create or replace function fn_seats_left (p_course_id in courses.course_id%type) return varchar2 is 
  
  v_max_student courses.max_students%type;
  v_active_enrollment number;
  begin 
  select max_students into v_max_student from courses where course_id = p_course_id;
  
  select count(*) into v_active_enrollment from enrollments 
  where course_id = p_course_id and status ='Active';
  
  return v_max_student - v_active_enrollment;
  
  exception 
  when no_data_found then 
  return null;
  end;
  /
  
  begin 
  dbms_output.put_line (fn_seats_left(3));
  end;
  /
  show errors function fn_seats_left;
  
  
  -- function to calculate the average of a student draded score
  -- fn_student_average
  
  create or replace function fn_student_average(p_student_id in students.student_id%type) return varchar2 is
  v_average number;
  
  begin select round (avg (score), 2) into v_average
  from enrollments where student_id= p_student_id
  and score is not null;

return v_average;
end;
/

begin
dbms_output.put_line (fn_student_average(7));
end;
/

show errors function fn_student_average;


-- function to check if the student is allowed to enroll in a course
-- fn_can_enroll.

create or replace function fn_can_enroll (p_student_id in students.student_id%type,
p_course_id in courses.course_id%type)return varchar2 is
v_status students.status%type;
v_gpa students.gpa%type;
v_course_code courses.course_code%type;
v_count number;
begin
begin 
-- check the student exist
select status, gpa into v_status, v_gpa from students where student_id = p_student_id;
exception 
when no_data_found then 
return 'student not exist';
end;

-- check student active 
if v_status <> 'Active' or v_status is null then
return 'student not active';
end if;

-- check course exist 

begin 
select course_code into v_course_code from courses where course_id = p_course_id;
exception 
when no_data_found then 
return 'the course not exist';
end;

-- check student not enrolled
select count (*) into v_count from enrollments where student_id = p_student_id and course_id = p_course_id;
if v_count > 0 then
return 'already enrolled';
end if;

-- check level courses require
if fn_seats_left (p_course_id)<= 0 then
return 'course full';
end if;

if substr(regexp_substr(v_course_code, '[0-9]+'),1, 1)='5' 
and nvl (v_gpa, 0) < 3.0 then 
return 'gpa too low';
end if;
return 'OK';
end;
/
--test
select fn_can_enroll(7, 4)
from dual;

show errors function fn_can_enroll;

  