/* SECTION A : Filtering,Sorting and Expressions */

/* A1) Showing columns (firstname,lastname and email) of students with a GPA >=3.5 and 
ordering in descending order from higher to lower */
SELECT first_name,last_name,email FROM students
where gpa>=3.5
order by gpa desc;

/* A2) Showing course_name, course_code,instructor for all courses in department of computer science that carry 4 credits*/
select course_code,course_name,instructor from courses
where department IN ('Computer Science') and credits=4;

/* A3) Making a reporting using CASE showing students'name, column showing their academic classificaiton 
based on their gpas i.e student with gpa>=3.7 is in "Honors",3.0=<gpa>=3.69 is in "good",gpa<3.0 is in "probation"*/

select first_name||' '||last_name as Student_name,
case
when gpa>=3.7 then 'Honors'
when gpa>=3.0 and gpa<=3.69 then 'Good'
when gpa<3.0 then 'Probation'
end as classification
from students;

/*A4) showing name,enrollment_date for students whose email domain is 'email.com' 
and enrolled on or after 2024-01-01 and sorting from early to later dates #USE Enrollment_date from students table# */

select first_name,enrollment_date from students
where email Like '%email.com' and enrollment_date>= DATE' 2024-01-01';\

COMMIT











