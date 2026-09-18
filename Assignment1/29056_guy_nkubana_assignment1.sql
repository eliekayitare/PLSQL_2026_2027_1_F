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

---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- B1. For each department, show the department name and the average salary of its employees, rounded to 2 decimal places. Order by average salary descending.
select department, round(AVG(salary),2) as average_salary from EMPLOYEES group by DEPARTMENT order by avg(salary) desc;
-- Used round() to round off to 2 decimal places and avg() to find the average salary.

-- B2. Show each course's course name and how many students are enrolled in it (count of rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by enrollment count descending.
select c.course_name, count(e.enrollment_id) as enrollment_count
from courses c
left join enrollments e on c.course_id = e.course_id
group by c.course_name
order by enrollment_count desc;
-- Used a left join so courses with no matching enrollments still show up with a count of 0 instead of being dropped

-- B3. Using HAVING, list only the courses that have more than 5 enrollments.
select c.course_name, count(e.enrollment_id) as enrollment_count
from courses c
join enrollments e on c.course_id = e.course_id
group by c.course_name
having count(e.enrollment_id) > 5;
-- Used having instead of where since the filter is on an aggregated count, not a raw column

-- B4. For each student, show their full name and their average score across all their enrollments, but only include students who have at least one enrollment with a non-NULL score. Round the average to 1 decimal place.
select s.first_name, s.last_name, round(avg(e.score),1) as average_score
from students s
join enrollments e on s.student_id = e.student_id
where e.score > 0
group by s.first_name, s.last_name;
-- Filtered out null scores before grouping so avg() only calculates over enrollments that actually have a score

-- B5. Find the highest, lowest, and average GPA across all students in a single query, each in its own labeled column.
select max(gpa) as highest_gpa, min(gpa) as lowest_gpa, round(avg(gpa),2) as average_gpa
from students;
-- Used three aggregate functions in one select since they all read from the same table with no grouping needed

---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------


