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
where e.score IS NOT NULL 
group by s.first_name, s.last_name;
-- Filtered out null scores before grouping so avg() only calculates over enrollments that actually have a score

-- B5. Find the highest, lowest, and average GPA across all students in a single query, each in its own labeled column.
select max(gpa) as highest_gpa, min(gpa) as lowest_gpa, round(avg(gpa),2) as average_gpa
from students;
-- Used three aggregate functions in one select since they all read from the same table with no grouping needed

---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- C1. List each enrollment as: student full name, course name, and grade. For all enrollments, using an inner join across the three relevant tables.
select s.first_name || ' ' || s.last_name as student_name, c.course_name, e.grade
from enrollments e
join students s on e.student_id = s.student_id
join courses c on e.course_id = c.course_id;
-- Used || to concatenate first and last name into one column and joined all three tables since enrollments only stores ids

-- C2. List every course together with the department's budget for the department that offers it (match on courses.department to departments.department_name). Include courses even if no matching department budget is found.
select c.course_name, d.budget
from courses c
left join departments d on c.department = d.department_name;
-- Used a left join so courses keep showing up even if their department has no matching row in departments

-- C3. Using a self-join on EMPLOYEES, list every employee's name next to their manager's name. For employees with no manager, show 'No Manager' instead of NULL.
select e1.first_name || ' ' || e1.last_name as employee_name,
nvl(e2.first_name || ' ' || e2.last_name, 'No Manager') as manager_name
from employees e1
left join employees e2 on e1.manager_id = e2.employee_id;
-- Joined the employees table to itself, using nvl() to replace nulls with 'No Manager' for employees with no manager_id

-- C4. List all students who have no enrollments at all (use a JOIN and filter for the missing side; do not use a subquery here).
select s.first_name, s.last_name
from students s
left join enrollments e on s.student_id = e.student_id
where e.enrollment_id is null;
-- Used a left join then filtered for rows where the enrollments side came back null, meaning no match existed

-- C5. List every department along with the name of its manager (join DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in that department (from EMPLOYEES.department matching by name). One row per department.
select d.department_name,
m.first_name || ' ' || m.last_name as manager_name,
count(e.employee_id) as employee_count
from departments d
left join employees m on d.manager_id = m.employee_id
left join employees e on e.department = d.department_name
group by d.department_name, m.first_name, m.last_name;
-- Used two separate joins on employees, one for the manager lookup and one for counting all employees in that department

---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- D1. Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL Programming" (course code CS202).
select first_name, last_name
from students
where student_id in (
  select e.student_id
  from enrollments e
  join courses c on e.course_id = c.course_id
  where c.course_code = 'CS202'
);
-- Used an in subquery to first find the student_ids enrolled in CS202, then filtered students against that list

-- D2. Using a correlated subquery, list every course whose average enrollment score is above the overall average score across all enrollments.
select c.course_name
from courses c
where (
  select avg(e.score)
  from enrollments e
  where e.course_id = c.course_id
) > (
  select avg(score) from enrollments
);
-- The inner subquery re-runs for each course (correlated by course_id) and compares it against the overall average from a second, non-correlated subquery

-- D3. Find the employee(s) with the highest salary in their own department, using a correlated subquery.
select first_name, last_name, department, salary
from employees e1
where salary = (
  select max(salary)
  from employees e2
  where e2.department = e1.department
);
-- Correlated the inner query to the outer employee's department so each row is compared only against others in the same department

-- D4. Using IN with a subquery, list the names of courses that have never had a single enrollment.
select course_name
from courses
where course_id not in (
  select course_id from enrollments where course_id is not null
);
-- Used not in with a subquery of all course_ids that do have enrollments, added is not null to avoid the classic not in + null trap

---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

-- E1. Add a new column advisor_id NUMBER to the STUDENTS table, referencing employees(employee_id).
alter table students add advisor_id number;
alter table students add constraint fk_students_advisor foreign key (advisor_id) references employees(employee_id);
-- Split it into two statements: one to add the column, one to add the foreign key constraint pointing to employees

-- E2. Write an UPDATE statement that raises the salary of every employee in the "Engineering" department by 5%.
update employees set salary = salary * 1.05 where department = 'Engineering';
-- Multiplied the existing salary by 1.05 to apply a 5% raise only to Engineering employees

-- E3. Write a DELETE statement that removes all enrollments with status = 'Active' and a grade of 'C' and a score below 73. First, the SELECT used to confirm the affected rows.
select * from enrollments where status = 'Active' and grade = 'C' and score < 73;
-- Ran this first to see exactly which rows would be deleted before actually deleting anything

delete from enrollments where status = 'Active' and grade = 'C' and score < 73;
-- Same three conditions as the select above, so only the confirmed rows get removed

-- E4. Create a view called honor_roll showing full name, GPA, and enrollment date of every student with GPA >= 3.7, ordered by GPA descending. Then the query to check it.
create view honor_roll as
select s.first_name || ' ' || s.last_name as full_name, s.gpa, s.enrollment_date
from students s
where s.gpa >= 3.7
order by s.gpa desc;
-- Created the view with the filter and ordering baked in, so anyone querying it doesn't need to repeat the logic. I had to grant create view through system for this command to run

select * from honor_roll;
-- Simple check query to confirm the view returns the expected honors students

---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------


-- F1 (Bonus). Using a window function, rank students by GPA within their own enrollment cohort (grouped by enrollment_date).
select first_name, last_name, enrollment_date, gpa,
rank() over (partition by enrollment_date order by gpa desc) as gpa_rank
from students;
-- Used rank() with partition by enrollment_date to restart the ranking for each distinct enrollment date, treating it as its own cohort