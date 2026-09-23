-- My Assignment 1

----- Section A: Filtering, Sorting, and Expressions

--A1. List the first name, last name, and email of all students with a GPA of 3.5 or higher,ordered from highest to lowest GPA.

select first_name, last_name, email
from students
where gpa >= 3.5
order by gpa desc;

--A2.  List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor.
select course_name, course_code, instructor
from courses
where department = 'Computer Science' and credits = 4;

--A3.  Using CASE, produce a report of every student's name and a new column standing that shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0.
 
select first_name || ' ' || last_name as Full_name,GPA,
case
when gpa>=3.7 then 'Honors'
when gpa<=3.69 and gpa>=3.0 then 'Good'
ELSE 'Probation' 
END as STANDING
from students;

-- A4. List all students whose email domain is email.com and who enrolled on or after 1-JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date from STUDENTS, not ENROLLMENTS.)

select first_name || ' ' || last_name as Full_name, enrollment_date
from students
where email like '%@email.com' and enrollment_date >= DATE '2024-01-01'
order by enrollment_date asc;


-- Section B: Aggregation and Grouping

--B1. For each department, show the department name and the average salary of itsemployees, rounded to 2 decimal places. Order by average salary descending.

select d.department_name, ROUND(AVG(e.salary),2) as average_salary
from departments d left JOIN employees e
ON d.department_name=e.department
GROUP BY d.department_name
ORDER BY average_salary DESC;

--B2. Show each course's course name and how many students are enrolled in it (count of rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by enrollment count descending.

select c.course_name, COUNT(e.student_id) as enrollment_count
from courses c left JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;

--B3. Using HAVING, list only the courses that have more than 5 enrollments.
select c.course_name,
COUNT(e.student_id) AS enrollment_count
FROM courses c
JOIN enrollments e
ON c.course_id=e.course_id
GROUP BY c.course_name 
HAVING COUNT(e.student_id)>5;

--B4. For each student, show their full name and their average score across all their enrollments, but only include students who have at least one enrollment with a non-NULL score. Round the average to 1 decimal place.

select s.first_name || ' ' || s.last_name as Full_name, ROUND(AVG(e.score),1) as average_score
from students s JOIN enrollments e
ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY average_score DESC;

--B5. Find the highest, lowest, and average GPA across all students in a single query, each in its own labeled column.

select MAX(gpa) as highest_gpa, MIN(gpa) as lowest_gpa, ROUND(AVG(gpa),2) as average_gpa
from students;