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
-- this query retrieves the course name, course code, and instructor for courses that
-- belong to the 'Computer Science' department and have 4 credits.


-- A3
select first_name||' '||last_name as Names,
    case when gpa >= 3.7 then 'Honors'
        when gpa between 3.0 and 3.69 then 'Good'
        else 'Probation' 
        end as Grading
from students;
-- this query concatenates the first name and last name of students into a single column
-- called 'Names' and assigns a grading category based on their GPA using a CASE statement.
-- Students with a GPA of 3.7 or higher are labeled as 'Honors', those with a GPA between 3.0
-- and 3.69 are labeled as 'Good', and those below 3.0 are labeled as 'Probation'.


-- A4
