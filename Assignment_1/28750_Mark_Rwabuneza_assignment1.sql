-- work done by Mark Rwabuneza
---------------------------------------------------------------------

-- -----SECTION A: Filtering, Sorting, and Expressions ------

-- A1
select first_name, last_name, email
from students
where gpa > 3.5
order by gpa DESC;
-- this query selects the first name, last name, and email of students who have a GPA
-- greater than 3.5 and orders the results in descending order based on GPA.


-- A2
select course_name, course_code, instructor
from courses
where department = 'Computer Science'
and credits = 4;
-- this query selects the course name, course code, and instructor for courses that
-- belong to the 'Computer Science' department and have 4 credits.


-- A3
select first_name||' '||last_name as Names,
    case when gpa >= 3.7 then 'Honors'
        when gpa between 3.0 and 3.69 then 'Good'
        else 'Probation' 
        end as Grading
from students;
-- this query concatenates the first name and last name of students into a single column
-- called 'Names' and assigns a grading category based on their GPA from the CASE statement.
-- Students with a GPA of 3.7 or higher are labeled as 'Honors', those with a GPA between 3.0
-- and 3.69 are labeled as 'Good', and those below 3.0 are labeled as 'Probation'.


-- A4
select first_name||' '||last_name as Names, enrollment_date
from students
where email like '%email.com'
and enrollment_date >= date '2024-01-01'
order by enrollment_date DESC;
-- this query shows the concatenated first and last names of students together with their enrollment dates.
-- It filters the results to include only students whose email ends with 'email.com' and who enrolled on or
-- after January 1, 2024. The results are ordered by enrollment date in descending order.

-- ---------------------------------------------------------------------------------------------------------------


-- -----SECTION B: Aggregation and Grouping ------

-- B1
select department, round(avg(salary), 2) as average_salary
from employees
group by department
order by average_salary DESC;
-- this query calculates the average salary for each department in the employees table,
-- rounding the result to two decimal places. The results are grouped by department and also
-- ordered by the average salary in descending order.


-- B2
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
-- this query counts the number of enrollments for each course by performing a 
-- LEFT JOIN between the courses and enrollments tables. It groups the results by course ID 
-- and course name, and orders the results in descending order based on the enrollment count.
-- This allows us to see which courses have the highest number of enrollments.


-- B3
select * from students;