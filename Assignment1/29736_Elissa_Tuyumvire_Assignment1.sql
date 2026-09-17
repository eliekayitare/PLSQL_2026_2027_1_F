-- Section A : Filtering, Sorting and Expressions.

-- A1: Selecting students with GPA >= 3.5 ordered by GPA descending.
select first_name,last_name,email from students where gpa>=3.5 order by gpa desc;

-- A2: Selecting course name, code, and instructor for 4-credit CS courses.
select course_name, course_code, instructor from courses 
where department = 'Computer Science' and credits = 4;


-- A3: Using CASE statement to assign academic standing based on GPA.
select first_name, last_name, gpa,
           case 
           when gpa >= 3.7 then 'Honors'
           when gpa between 3.0 and 3.69 then 'Good'
           else 'Probation'
       end as standing
from students;


-- A4: Filtering students with email domain 'email.com' enrolled on or after 1-JAN-2024.
select first_name, last_name, enrollment_date
from students
where email like '%email.com'
  and enrollment_date >= to_date('2024-01-01', 'YYYY-MM-DD')
order by enrollment_date asc;