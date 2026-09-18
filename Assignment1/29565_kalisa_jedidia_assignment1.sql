--Section A
--A1.Lists the first name, last name, and email of all students with a GPA of 3.5 or higher, ordered from highest to lowest GPA.
select first_name,last_name,email,gpa from students where gpa >= 3.5 order by gpa desc; 
--A2. Lists all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor. 
select course_name,course_code,instructor from courses where department like'Computer Science' and credits= 4 ;
--A3 a report of every student's name and a new column standing that shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0. 
select first_name ,last_name , case when gpa>=3.7 then 'Honors' when gpa between 3.0 and 3.69 then 'Good'  else 'probation' end as gpa_level  from students;
--A4 List all students whose email domain is email.com and who enrolled on or after 1JAN-2024, showing name and enrollment date, sorted by enrollment date.
select first_name ,last_name,enrollment_date from students where email like '%email.com' and enrollment_date >= date '2024-01-01' order by enrollment_date ;

