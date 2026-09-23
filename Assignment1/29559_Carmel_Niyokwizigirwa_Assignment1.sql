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

--Section C: Joins

--C1. List each enrollment as: student full name, course name, and grade. For all enrollments, using an inner join across the three relevant tables.

SELECT s.first_name||' '||s.last_name as full_name,
c.course_name, e.grade
from students s 
INNER JOIN enrollments e 
ON s.student_id=e.student_id 
INNER JOIN courses c 
ON e.course_id=c.course_id;

--C2. List every course together with the department's budget for the department that offers it (match on courses.department to departments.department_name). Include courses even if no matching department budget is found.

SELECT c.course_name, d.budget 
FROM courses c 
LEFT JOIN departments d 
ON c.department = d.department_name;

--C3. Using a self-join on EMPLOYEES, list every employee's name next to their manager's name. For employees with no manager, show 'No Manager' instead of NULL.

SELECT e.first_name || ' ' || e.last_name AS full_name,
  CASE
 WHEN e.manager_id IS NULL THEN 'No Manager'
  ELSE i.first_name || ' ' || i.last_name
  END AS manager
FROM employees e
LEFT JOIN employees i
 ON e.manager_id = i.employee_id;

 --C4. List all students who have no enrollments at all (use a JOIN and filter for the missing side; do not use a subquery here).

SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

--C5. List every department along with the name of its manager (join DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in that department (from EMPLOYEES.department matching by name). One row per department.

SELECT d.department_name, 
  CASE
 WHEN d.manager_id IS NULL THEN 'No Manager'
  ELSE e.first_name || ' ' || e.last_name
  END AS manager,
  COUNT(emp.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees e ON d.manager_id = e.employee_id
LEFT JOIN employees emp ON d.department_name = emp.department
GROUP BY d.department_name, d.manager_id, e.first_name, e.last_name
; 

--Section D: Subqueries

--D1. Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL Programming" (course code CS202).

select first_name || ' ' || last_name as full_name from students 
where student_id in (select student_id from enrollments where course_id = (
    select course_id from courses where course_code = 'CS202') );

--D2. Using a correlated subquery, list every course whose average enrollment score is above the overall average score across all enrollments.

select course_name from courses c
where (select AVG(score) from enrollments e
where e.course_id = c.course_id) > (select AVG(score) from enrollments);

--D3.  Find the employee(s) with the highest salary in their own department, using a correlated subquery (i.e., the employee's salary equals the max salary among employees in the same department).

select first_name || ' ' || last_name as full_name, salary, department from employees e1
where e1.salary = (select MAX(salary) from employees e2 where e2.department = e1.department);

--D4. Using IN with a subquery, list the names of courses that have never had a single enrollment.

select course_name from courses where course_id not in (
    select course_id from enrollments );


--Section E: Data Definition & Manipulation

--E1. Add a new column advisor_id NUMBER to the STUDENTS table, referencing employees(employee_id). Write the ALTER TABLE statement (do not just describe it).

alter table students add advisor_id number references employees(employee_id);

--E2. Write an UPDATE statement that raises the salary of every employee in the "Engineering" department by 5%.

update employees
set salary = salary * 1.05
where department = 'Engineering';

--E3. Write a DELETE statement that removes all enrollments with status = 'Active' and a grade of 'C' and a score below 73. 
--Before writing the DELETE, write the equivalent 
--SELECT you used to confirm which rows would be affected (include both in your submission).

select * from enrollments where status = 'Active' and grade = 'C' and score < 73;
delete from enrollments where status = 'Active' and grade = 'C' and score < 73;

--E4. Create a view called honor_roll that shows the full name, GPA, and enrollment date of every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single SELECT * FROM honor_roll query that would be used to check it.

create view honor_roll as
select first_name || ' ' || last_name as full_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
select * from honor_roll;


--Section F: Bonus

--F1. Using a window function (RANK() or DENSE_RANK()), rank students by GPA within their own enrollment cohort (group by enrollment_date, treating each distinct date as a cohort). Show student name, enrollment date, GPA, and rank.

select 
first_name || ' ' || last_name AS student_name,enrollment_date,gpa,
DENSE_RANK() over (
partition by enrollment_date 
order by gpa DESC) as cohort_rank
from students
order by enrollment_date , cohort_rank;