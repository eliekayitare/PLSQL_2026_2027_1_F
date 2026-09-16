-- A1. List the first name, last name, and email of all students with a GPA of 3.5 or higher, ordered from highest to lowest GPA.
select first_name, last_name, email from students where gpa >= 3.5 order by gpa desc;
-- Only selected those 3 because thats what the question asked to be displayed and used order by desc to order the results in descending order

-- A2. List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor.
select course_name, course_code, instructor from courses where department = 'Computer Science' and credits = 4;
-- Used and to combine two conditions in a single query

-- A3.Using CASE, produce a report of every student's name and a new column standing that shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0.
select first_name, last_name,
case
when gpa >= 3.7 then 'Honors'
when gpa between 3.0 and 3.69 then 'Good'
when gpa < 3.0 then 'Probation'
ELSE 'Invalid'
end as standing
from students;
-- Used between on the 'Good category' instead of using  greater than and less that, I also created 'Standing' to hold the comments regarding the grades using end as. 

-- A4. List all students whose email domain is email.com and who enrolled on or after 1JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date from STUDENTS, not ENROLLMENTS.)
select first_name, last_name, enrollment_date from students WHERE email like '%@email.com%' and enrollment_date >= DATE '2024-01-01' order by enrollment_date;
-- Used like to make sure returned records have email.com as domain and order by I didnt specify desc or asc since it wasnt specified so it automatically went default(asc).