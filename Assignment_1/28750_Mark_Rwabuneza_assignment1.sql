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
select c.course_name, count(e.enrollment_id) as enrollment_count
from courses c
left join enrollments e on c.course_id = e.course_id
group by c.course_id, c.course_name
having count(e.enrollment_id) > 5;
-- Use HAVING to display only courses with more than 5 enrollments,
-- joining courses to enrollments to retrieve course names.


-- B4
select s.first_name||' '||s.last_name as Names, round(avg(e.score), 1) as average_score
from students s
inner join enrollments e on s.student_id = e.student_id
group by s.student_id, s.first_name, s.last_name;
-- Calculate each student's average score across their enrollments rounded to 1 decimal place.
-- The WHERE clause ensures students have at least one non-NULL score, and joins retrieve full names.


-- B5
select 
    round(max(gpa), 1) as max_gpa,
    round(min(gpa), 1) as min_gpa,
    round(avg(gpa), 1) as avg_gpa
from students;
-- this query calculates the maximum, minimum, and average GPA of all students in the students table,
-- rounding each result to one decimal place. It provides a summary of the GPA distribution among students.

-- ---------------------------------------------------------------------------------------------------------------


-- -----SECTION C: Joins ------

-- C1
select s.first_name||' '||s.last_name as Names, c.course_name, e.grade
from students s
inner join enrollments e on s.student_id = e.student_id
inner join courses c on e.course_id = c.course_id;
-- this query retrieves the full names of students, the names of the courses they are enrolled in,
-- and their corresponding grades. It uses INNER JOINs to combine data from the students, enrollments,
-- and courses tables based on matching student IDs and course IDs.


-- C2
select c.course_name, d.budget as department_budget
from courses c
left join departments d on c.department = d.department_name;
-- this query retrieves the names of courses along with the budget of their respective departments.
-- It uses a LEFT JOIN to include all courses, even if their department does not have a
-- budget specified in the departments table.


-- C3
select e.first_name||' '||e.last_name as Names, nvl(m.first_name||' '||m.last_name, 'No Manager') as Manager
from employees e
left join employees m on e.manager_id = m.employee_id;
-- this query retrieves the full names of employees along with the full names of their managers.
-- It uses a LEFT JOIN to include all employees, even if they do not have a manager.


-- C4
select s.student_id, s.first_name||' '||s.last_name as Names
from students s
left join enrollments e on s.student_id = e.student_id
where e.enrollment_id is null;
-- this query retrieves the student IDs and full names of students who are not enrolled in any courses.


-- C5
select d.department_name, nvl(m.first_name || ' ' || m.last_name, 'No Manager') as manager_name, nvl(dept_counts.emp_count, 0) as employee_count
from departments d
left join employees m on d.manager_id = m.employee_id
left join (
    select department, count(*) as emp_count
    from employees
    group by department
) dept_counts on d.department_name = dept_counts.department;
-- this query retrieves the names of departments along with the full names of their respective managers
-- and the number of employees in each department.
-- It uses a LEFT JOIN to include all departments, even if they do not have a manager assigned.

-- ---------------------------------------------------------------------------------------------------------------


-- -----SECTION D: Subqueries ------

-- D1
select first_name||' '||last_name as Names
from students
where student_id in(
    select student_id
    from enrollments
    where course_id = (
        select course_id
        from courses
        where course_code = 'CS202')
);
-- List the names of students enrolled in 'PL/SQL Programming' (CS202)
-- using nested subqueries without joins.


-- D2
select c.course_name
from courses c
where (
    select avg(e.score)
    from enrollments e
    where e.course_id = c.course_id
) > (
    select avg(score)
    from enrollments
);
-- this query retrieves the names of courses where the average score of students
-- enrolled in that course is greater than the overall average score across all courses.
-- It uses a correlated subquery to compare each course's average score with the overall average score.


-- D3
select e1.first_name||' '||e1.last_name as Names, e1.department, e1.salary
from employees e1
where e1.salary > (
    select max(e2.salary)
    from employees e2
    where e2.department = e1.department
);
-- this query retrieves the names, departments, and salaries of employees whose salary is
-- greater than the maximum salary of their respective departments.


-- D4
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);
-- this query retrieves the names of courses that have no enrollments.
-- It uses a subquery to find all course IDs that are present in the enrollments table and
-- then selects courses whose IDs are not in that list.


-- ---------------------------------------------------------------------------------------------------------------


-- -----SECTION E: Data Definition & Manipulation ------

-- E1
alter table students 
add advisor_id number
constraint fk_students_advisor references employees(employee_id);
-- Alter the STUDENTS table to add the advisor_id column as a foreign key
-- referencing the employee_id column in the EMPLOYEES table.


-- E2
update employees
set salary = salary * 1.05
where department = 'Engineering';
-- Increase the salary of all employees in the 'Engineering' department by 5%.
-- The UPDATE statement multiplies the current salary by 1.05 for employees in the specified department.


-- E3
select enrollment_id, student_id, course_id, grade, score, status
from enrollments
where status = 'Active'
and grade = 'C'
and score < 73;
-- Confirmation query to verify target records before running the DELETE statement to avoid accidental data loss.
-- This query retrieves the enrollment records that are active, have a grade of 'C', and a score less than 73.

delete from enrollments
where status = 'Active'
and grade = 'C'
and score < 73;
-- Delete statement removing the matching active enrollments with grade 'C' and score < 73:


-- E4
create or replace view honor_roll as
select first_name || ' ' || last_name as full_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
-- Create a view named honor_roll listing full name, GPA, and enrollment date
-- for students with a GPA of 3.7 or higher, ordered by GPA descending.

select * from honor_roll;
-- inspecting the query to verify the honor_roll view:


-- ---------------------------------------------------------------------------------------------------------------


-- -----SECTION F: Bonus ------

-- F1
select first_name || ' ' || last_name as student_name, enrollment_date, gpa,
dense_rank() over (
    partition by enrollment_date 
    order by gpa DESC
) as cohort_rank
from students
order by enrollment_date asc, cohort_rank asc;
-- Rank students by GPA within their enrollment date cohort using the
-- DENSE_RANK() window function, displaying student name, enrollment date,
-- GPA, and their assigned cohort rank.