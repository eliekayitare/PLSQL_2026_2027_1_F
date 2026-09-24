-- SECTION A: Filtering, Sorting, and Expressions

-- A1: List students with GPA 3.5 or higher, showing first name, last name
-- ordered from highest to lowest GPA.
-- SELECT retrieves the student's names and email, WHERE filters students with GPA >= 3.5,
-- and ORDER BY sorts the results from the highest GPA to the lowest.

select first_name, last_name, email 
from students 
where gpa >= 3.5 
order by gpa desc;

-- A2: List all courses in the "Computer Science" department with 4 credits
-- WHERE filters courses by the Computer Science department and exactly 4 credits.

select course_name, course_code, instructor
from courses
where department = 'Computer Science'
and credits = 4;

-- A3: Using CASE, produce a report of every student's name and a new column standing
-- Concatenation combines first and last names, while CASE assigns a standing based on GPA:
-- Honors for 3.7+, Good for 3.0+, and Probation for lower GPAs.

select first_name || ' ' || last_name as full_name,
case 
when gpa >= 3.7 then 'Honors'
when gpa >= 3.0 then 'Good' 
else 'Probation'
end as standing
from students;


-- A4: List students with an email.com domain who enrolled on or after 1-JAN-2024.
-- LIKE filters emails ending with @email.com, while the date condition selects
-- students enrolled on or after January 1, 2024. ORDER BY sorts by enrollment date.

SELECT first_name || ' ' || last_name AS full_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- SECTION B: Aggregation and Grouping

-- B1: show the department name and the average salary of its employees
-- AVG calculates the average salary for each department, GROUP BY creates one group
-- per department, ROUND limits the result to two decimal places, and ORDER BY sorts the averages.


select department, round(avg(salary), 2) as average_salary
from employees
group by department
order by average_salary desc;

-- B2: Show each course's course name and how many students are enrolled in it,
-- LEFT JOIN keeps all courses even when they have no enrollments, COUNT counts
-- the enrollments for each course, and GROUP BY groups the results by course.

select c.course_name,
count(e.course_id) as enrollment_count
from courses c
left join enrollments e
on c.course_id = e.course_id
group by c.course_id, c.course_name
order by enrollment_count desc;

-- B3: Using HAVING, list only the courses that have more than 5 enrollments.
-- LEFT JOIN combines courses with their enrollments, GROUP BY creates one group per course,
-- and HAVING filters the groups to keep only courses with more than 5 enrollments.

select c.course_name,
count(e.course_id) as enrollment_count
from courses c
left join enrollments e
on c.course_id = e.course_id
group by c.course_id, c.course_name
having count(e.course_id) > 5;

-- B4: Show each student's full name and average score
-- across their enrollments. Only students with at least
-- one non-NULL score are included.
-- JOIN connects students with their enrollments, WHERE removes NULL scores,
-- AVG calculates each student's average score, and ROUND displays one decimal place.


select s.first_name || ' ' || s.last_name as full_name, round(avg(e.score), 1) as average_score
from students s
join enrollments e
on s.student_id = e.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name;

-- B5: Show the highest, lowest, and average GPA
-- for all students in one query.
--  MAX, MIN, and AVG are aggregate functions used to calculate the highest,
-- lowest, and average GPA from all students.


select max(gpa), min(gpa), avg(gpa)
from students;


-- SECTION C: JOINS

-- C1:  Display each enrollment with the student's full name,
-- course name, and grade using INNER JOINs.
-- The first JOIN connects students to enrollments and the second JOIN connects
-- enrollments to courses, allowing the student's name, course name, and grade to be displayed.

select s.first_name || ' ' || s.last_name as full_name, 
c.course_name, e.grade
from students s
join enrollments e
on s.student_id = e.student_id
join courses c
on e.course_id = c.course_id;

-- C2: Show every course and the budget of its matching department.
-- LEFT JOIN keeps every course and matches it with its department to retrieve
-- the department name and budget.

select c.course_name, d.department_name, d.budget
from courses c
left join departments d
on c.department = d.department_name;

-- C3: Display each employee's name and their manager's name.
-- The employees table is joined to itself using employee IDs so that each employee
-- can be matched with their manager. CASE displays "No manager" when no manager exists.


select e.first_name || ' ' || e.last_name as employee_name,
case when m.employee_id is null then 'no manager'
else m.first_name || ' ' || m.last_name
end as manager_name
from employees e
left join employees m
on e.manager_id = m.employee_id;

-- C4: List all students who have no enrollments at all
-- LEFT JOIN keeps all students, and WHERE IS NULL identifies students whose
-- matching enrollment record does not exist.


select s.student_id, s.first_name, s.last_name
from students s
left join enrollments e
on s.student_id = e.student_id
where e.student_id is null;

-- C5: List of every department with manager name
-- and the number of employees in that department
-- LEFT JOIN connects departments with their managers and employees.
-- COUNT counts employees in each department, while GROUP BY produces one result per department.


select d.department_name, m.first_name|| ' ' || m.last_name as manager_name,
count(e.employee_id) as employee_count
from departments d
left join employees m
on d.manager_id = m.employee_id
left join employees e
on e.department = d.department_name
group by d.department_name, m.first_name, m.last_name;

-- SECTION D: Subqueries

-- D1:  list of names of students who are enrolled in "PL/SQL Programming" (course code CS202)
-- The subquery finds student IDs enrolled in course CS202, and the outer query
-- uses those IDs to display the students' names.

select s.first_name, s.last_name
from students s
where s.student_id in (
select e.student_id
from enrollments e
join courses c on e.course_id = c.course_id
where c.course_code = 'CS202'
)
order by s.last_name, s.first_name;

-- D2:  list of every course whose average enrollment score 
-- is above the overall average score across all enrollments
-- The first subquery calculates the average score for each course, while the second
-- calculates the overall average. The outer query keeps courses above the overall average.

select c.course_id, c.course_name
from courses c
where (
select avg(e.score)
from enrollments e
where e.course_id = c.course_id
) > (
select avg(score)
from enrollments
);

-- D3: The employee(s) with the highest salary in their own department
-- The correlated subquery finds the maximum salary within the employee's department,
-- and the outer query returns employees whose salary equals that departmental maximum.

select e.employee_id, e.first_name, e.last_name, e.department, e.salary
from employees e
where e.salary = (
select max(e2.salary)
from employees e2
where e2.department = e.department
);

-- D4: list of names of courses that have never had a single enrollment
-- The subquery returns course IDs that appear in enrollments, and NOT IN selects
-- courses whose IDs are not found in the enrollment records.
select c.course_id, c.course_name
from courses c
where c.course_id not in (
select e.course_id
from enrollments e
);

-- SECTION E: Data Definition & Manipulation

-- E1: Add advisor_id column to students and reference employees.
-- ALTER TABLE adds the advisor_id column to STUDENTS, and the FOREIGN KEY constraint
-- links advisor_id to employee_id in the EMPLOYEES table.

ALTER TABLE students
ADD advisor_id NUMBER;
ALTER TABLE students
ADD CONSTRAINT fk_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);

-- E2: Increase the salary of Engineering employees by 5%.
-- UPDATE changes the salary values by multiplying them by 1.05, which increases
-- the salary by 5%, while WHERE limits the update to Engineering employees.

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3: Display the students that will be deleted and delete the selected records
-- The SELECT first identifies active enrollments with grade C and scores below 73.
-- The DELETE then removes records matching the same conditions.

select * from enrollments
where status = 'Active'
and grade = 'C'
and score < 73;


delete from enrollments
where status = 'Active'
and grade = 'C'
and score < 73;
  
-- E4: Create the honor_roll view for students with GPA 3.7 and above,
-- sorted from highest GPA to lowest
-- CREATE OR REPLACE VIEW creates a reusable virtual table containing students
-- with GPA 3.7 or higher and displays them in descending GPA order.

create or replace view honor_roll as
select first_name || ' ' || last_name as full_name,
gpa,enrollment_date
from students
where gpa >= 3.7
order by gpa desc;

-- Section F: Bonus

-- F1: Rank students by GPA within their enrollment cohort,
-- RANK assigns a GPA ranking within each enrollment-date group.
-- PARTITION BY creates separate groups, while ORDER BY ranks students from highest GPA to lowest.

select first_name || ' ' || last_name as full_name,
enrollment_date,gpa,
RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM   students
ORDER BY enrollment_date, gpa_rank;


