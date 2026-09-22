-- SECTION A
-- A) Selecting students with GPA>=3.5 ORDERED IN DESCENDING GPA
select first_name, last_name, email 
from STUDENTS 
where gpa>=3.5 
ORDER BY gpa DESC;


-- A2) Selecting the course name, course code and instructor
-- of all courses in Computer Science Department that has 4 credits
select course_name,course_code,instructor
from COURSES
where department='Computer Science'
and credits=4;


-- A3) Using case condition to create a report of students' name
-- for students with gpa>=3.7 (Honors)
-- for students between 3.0 and 3.69 (Good)
-- for students below 3.0 (Probation)
select first_name || ' ' || last_name as Full_name,GPA,
case
when gpa>=3.7 then 'Honors'
when gpa<=3.69 and gpa>=3.0 then 'Good'
ELSE 'Probation' 
END as STANDING
from students;


-- A4) Showing all students name and enrollment date 
-- who enrolled on or after 1-JAN-2024
-- whose email domain is email.com 
-- sorted by enrollment 
select first_name|| ' ' || last_name as Full_names,enrollment_date
from STUDENTS
where email like '%email.com'
AND enrollment_date>= DATE '2024-01-01'
ORDER BY enrollment_date asc;

