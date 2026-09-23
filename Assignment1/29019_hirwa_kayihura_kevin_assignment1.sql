-- ================================================================================================================================
-- Course    : INSY 8311 - Database Development with PL/SQL
-- Assignment: Assignment 1 - SQL Mastery Report
-- Database  : Oracle Database 21c XE (XEPDB1)
-- Tool      : Oracle SQL Developer (VS Code Extension)
-- ================================================================================================================================
--
-- Setup: Data populated from the starter PDF.
-- Row counts: 50 students, 15 courses, 75 enrollments, 40 employees, 6 departments from the teacher.
--
-- Testing approach: Before writing each query I ran SELECT * on the relevant tables
-- to understand the column names and existing data:
--   select * from departments;
--   select * from courses;
--   select * from students;
--   select * from employees;
--   select * from enrollments;
--
-- ================================================================================================================================

--                                                         SECTION A

-- ================================================================================================================================

-- A1) List the first name, last name, and email of all students with a GPA of 3.5 or higher, ordered from highest to lowest GPA
select first_name, last_name, email from students where gpa >= 3.5 ORDER BY gpa desc;
-- used WHERE gpa >= 3.5 to catch 3.5 and anything above it, the question said "or higher"
-- so >= is the right operator not just >. ORDER BY gpa desc puts the highest GPA at the top
-- which is what the question wanted.




-- A2) List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor.
select course_name, course_code, instructor from courses 
where department = 'Computer Science' and credits = 4;
-- both conditions need to be true at the same time so I chained them with AND.
-- everything needed is already in the courses table so no join was necessary here,
-- just a straightforward filter on two columns.


-- A3) Using CASE, produce a report of every student's name and a new column standing that
-- shows 'Honors' for GPA >= 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything
-- below 3.0.

select first_name || ' ' || last_name as student_name, 
    CASE 
        when gpa >= 3.7 THEN 'Honors' 
        when gpa >=3.0   THEN 'Good'
        else 'Probation'
    end as Standing
from students;
-- the order of the WHEN clauses matters here. I put gpa >= 3.7 first because if I put
-- gpa >= 3.0 first it would catch honors students too since 3.7 is also >= 3.0 and Oracle
-- stops at the first WHEN that matches. ELSE at the end handles everything below 3.0
-- so no student can end up with a NULL standing.


-- A4) List all students whose email domain is email.com and who enrolled on or after 1-
-- JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date
-- from STUDENTS, not ENROLLMENTS.)

select first_name || ' ' || last_name as name, enrollment_date from STUDENTS where ENROLLMENT_DATE >=DATE '2024-01-01' and email like '%email.com' order by ENROLLMENT_DATE;
-- DATE '2024-01-01' is the correct Oracle syntax for a date literal, I initially tried just
-- writing '2024-01-01' as a plain string and it didnt behave right. the LIKE '%email.com'
-- matches any email that ends with that domain.
-- used enrollment_date from STUDENTS as instructed, not the one in ENROLLMENTS.

-- ================================================================================================================================

--                                                         SECTION B

-- ================================================================================================================================

-- B1) For each department, show the department name and the average salary of its
-- employees, rounded to 2 decimal places. Order by average salary descending.
-- Round method is outside because we're rounding off the avg salary

select department, round(AVG(salary),2) as avg_salary from EMPLOYEES group by DEPARTMENT order by avg_salary desc;
-- ROUND wraps around AVG because I want to round the final computed average, not round
-- individual salary values before they go into the average. GROUP BY department first so each
-- department gets its own row, then ORDER BY the alias to sort from highest to lowest.


-- B2) Show each course's course name and how many students are enrolled in it (count of
-- rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by
-- enrollment count descending.

-- select * from COURSES;

select courses.course_name, count(enrollments.enrollment_id) as enrolled_students from courses  
left join ENROLLMENTS
    on courses.course_id = enrollments.course_id group by courses.COURSE_NAME 
    order by enrolled_students desc;
-- LEFT JOIN is the important choice here. if I used INNER JOIN, courses with no enrollments
-- would completely disappear from the results since there would be no matching row on the
-- enrollments side. LEFT JOIN keeps all course rows and just shows 0 for those with nothing.


-- B3) Using HAVING, list only the courses that have more than 5 enrollments.

select courses.course_name  from courses left join ENROLLMENTS
    on courses.course_id = enrollments.course_id  group by courses.COURSE_NAME 
    having count(enrollments.enrollment_id) >5 order by count(enrollments.enrollment_id) desc;
-- I can't use WHERE to filter on the enrollment count because WHERE runs before the grouping
-- happens and at that point there is no count yet to compare against. HAVING runs after
-- grouping so thats where aggregate conditions belong. kept the same LEFT JOIN from B2 as well it's from the instructions.


-- B4) For each student, show their full name and their average score across all their enrollments, 
-- but only include students who have at least one enrollment with a non-NULL score.
-- Round the average to 1 decimal place.

-- select * from students;
-- select * from ENROLLMENTS;

select students.first_name || ' ' || students.last_name as full_name, 
round(avg(enrollments.score),1) as avg_score from students  
inner join enrollments on students.student_id = enrollments.student_id 
where enrollments.score is not null 
group by students.student_id, students.first_name,students.last_name;
-- switched to INNER JOIN here because I only want students that actually have enrollment records.
-- WHERE score IS NOT NULL then filters out enrollment rows where no score was recorded yet.
-- GROUP BY has to include student_id along with the name columns because Oracle requires every
-- non-aggregated column in the SELECT to be listed in GROUP BY, otherwise it throws an error.


-- B5) Find the highest, lowest, and average GPA across all students in a single query, each
-- in its own labeled column.

-- select * from students;
select max(gpa) as highest, min(gpa) as lowest, avg(gpa) as avg_gpa from students;
-- no GROUP BY needed since I want a single summary row across all students not one per group.
-- three aggregate functions in one SELECT each with its own alias so the output columns
-- have readable names instead of the default function names.

-- ================================================================================================================================

--                                                         SECTION C

-- ================================================================================================================================


-- C1) List each enrollment as: student full name, course name, and grade. For all enrollments,
-- using an inner join across the three relevant tables.


select 
students.first_name || ' ' || students.last_name as full_name, courses.course_name, enrollments.grade from students 
    inner join enrollments on students.student_id = enrollments.student_id 
    inner join courses on enrollments.course_id = courses.course_id;
-- joined students to enrollments on student_id to link each student to their enrollment rows,
-- then joined enrollments to courses on course_id to pull in the course name.
-- INNER JOIN both times since I only want rows where all three tables have a matching record.

-- C2) List every course together with the department's budget for the department that offers
-- it (match on courses.department to departments.department_name). Include courses even if no
-- matching department budget is found.


select courses.course_name, departments.budget from courses 
left join departments on courses.department = departments.department_name;
-- courses is the left table because the question says include courses even if no matching
-- department is found. LEFT JOIN keeps all course rows and just returns NULL for budget
-- when there is no department that matches.

select * from departments;


-- C3) Using a self-join on EMPLOYEES, list every employee's name next to their manager's
-- name. For employees with no manager, show 'No Manager' instead of NULL.



select emp.first_name || ' ' || emp.last_name as full_name, 
NVL(me.first_name, 'No Manager') as manager_name 
from employees emp left join employees me  on emp.manager_id = me.employee_id; 
-- a self join joins a table to itself so I gave EMPLOYEES two aliases, emp for the employee
-- and me for the manager row that the manager_id points to. LEFT JOIN so employees with no
-- manager_id still appear in the results instead of being filtered out. NVL then replaces
-- the NULL manager name with the string 'No Manager'.

select * from employees;

-- C4) List all students who have no enrollments at all (use a JOIN and filter for the missing
-- side; do not use a subquery here).


select students.first_name || ' ' || students.last_name as full_name from students 
left join enrollments on students.student_id = enrollments.student_id 
where enrollments.enrollment_date is null; 
-- this is the anti-join pattern. LEFT JOIN first so every student row is kept even if there
-- is no matching enrollment. the WHERE then filters for rows where the enrollment side came
-- back as NULL, which only happens when there was no match meaning that student has no enrollments.
-- the question specifically said no subquery so this join approach was the way to go.


-- C5) List every department along with the name of its manager (join
-- DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in
-- that department (from EMPLOYEES.department matching by name). One row per department.


select
    departments.DEPARTMENT_NAME, 
    NVL(mgr.first_name, 'No Manager') as manager_name, 
    count(emp.employee_id) as num_employee 
from departments 
left join employees mgr on departments.manager_id = mgr.employee_id 
left join employees emp on departments.department_name = emp.department 
group by departments.DEPARTMENT_ID, departments.department_name, mgr.first_name, mgr.last_name 
order by departments.department_name;
-- needed two separate joins to EMPLOYEES for two different purposes so I used two aliases.
-- mgr is for looking up the manager by manager_id, emp is for counting how many employees
-- belong to that department by matching the department name. without two aliases Oracle
-- wouldnt know which reference is which. GROUP BY includes department_id and both manager
-- name columns to satisfy Oracles strict grouping requirement.

select * from employees;


-- ================================================================================================================================

--                                                         SECTION D

-- ================================================================================================================================




-- D1) Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL
-- Programming" (course code CS202).

select first_name || ' ' || last_name as full_name from students 
where student_id in (select student_id from enrollments where course_id = (
    select course_id from courses where course_code = 'CS202'
) );
-- built the logic inside out. the innermost subquery gets the course_id for CS202 so I dont
-- have to hardcode a number. the middle subquery uses that course_id to get all student_ids
-- enrolled in it. the outer query then matches those student_ids to get the names.
-- no JOIN used as the question required.

-- D2) Using a correlated subquery, list every course whose average enrollment score is above
-- the overall average score across all enrollments.


SELECT course_name
FROM courses 
WHERE ( SELECT AVG(score) FROM enrollments  WHERE courses.course_id = enrollments.course_id) > (
    SELECT AVG(score)FROM enrollments
);
-- the right side of the comparison is a standalone subquery that computes the global average
-- score once across all enrollments. the left side is a correlated subquery because it references
-- courses.course_id from the outer query, which means it reruns for every course row and
-- computes that specific courses average. if that courses average is higher than the global
-- one the course passes the WHERE filter.

-- D3) Find the employee(s) with the highest salary in their own department, using a correlated
-- subquery (i.e., the employee's salary equals the max salary among employees in the same
-- department).



select emp1.first_name || ' ' || emp1.last_name as full_name, salary,department 
from employees emp1
where emp1.salary= (
    select max(emp2.salary) 
    from employees emp2
    where emp2.department = emp1.department
);
-- gave EMPLOYEES two aliases so the outer query (emp1) and the inner subquery (emp2) can
-- reference the same table independently. the correlated part is emp2.department = emp1.department
-- which ties the inner query to the current row being evaluated in the outer query.
-- that way each employee is compared against the max salary of their own department specifically.

-- D4) Using IN with a subquery, list the names of courses that have never had a single
-- enrollment.



select course_name from courses where course_id not in (
    select course_id from enrollments 
);
-- the subquery returns every course_id that shows up at least once in the enrollments table.
-- NOT IN then filters the outer query to only keep courses whose id is not in that list,
-- meaning they never had any enrollment. simple but it does exactly what the question asks.


-- ================================================================================================================================

--                                                         SECTION E

-- ================================================================================================================================

-- E1) Add a new column advisor_id NUMBER to the STUDENTS table, referencing
-- employees(employee_id). Write the ALTER TABLE statement (do not just describe it).

alter table students add advisor_id number references employees(employee_id);
-- REFERENCES employees(employee_id) sets up the foreign key constraint inline in the same
-- statement. this means any value inserted into advisor_id must already exist as an employee_id
-- in the EMPLOYEES table, Oracle will reject it otherwise.

-- E2) Write an UPDATE statement that raises the salary of every employee in the
-- "Engineering" department by 5%


update EMPLOYEES set salary = salary * 1.05 where department = 'Engineering';
-- multiplying salary by 1.05 is the same as adding 5% to the current value. the calculation
-- happens per row so each employee gets their own salary increased independently.
-- WHERE department = 'Engineering' scopes the update to only that department.



-- E3) Write a DELETE statement that removes all enrollments with status = 'Active' and a
-- grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you
-- used to confirm which rows would be affected (include both in your submission).

select * from enrollments where status = 'Active' and grade = 'C' and score < 73;
delete from enrollments where status = 'Active' and grade = 'C' and score < 73;
-- ran the SELECT first with the exact same WHERE conditions to preview which rows would be
-- affected before committing to the DELETE. once I confirmed the right rows were showing up
-- I ran the DELETE. both statements have identical conditions so what the SELECT showed
-- is exactly what the DELETE removed.

-- E4) Create a view called honor_roll that shows the full name, GPA, and enrollment date of
-- every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single
-- SELECT * FROM honor_roll query that would be used to check it.

create view honor_roll as 
select first_name || ' ' || last_name as full_name, gpa, enrollment_date from students where gpa >= 3.7 order by gpa desc;

select * from honor_roll;
-- a view stores the query definition not the actual data. when you SELECT from honor_roll Oracle
-- runs the underlying query at that moment against whatever is currently in students.
-- the SELECT * FROM honor_roll at the end is just to verify the view works and shows the right rows.

-- ================================================================================================================================

--                                                         SECTION F

-- ================================================================================================================================

-- Using a window function (RANK() or DENSE_RANK()), rank students by GPA
-- within their own enrollment cohort (group by enrollment_date, treating each distinct date as a
-- cohort). Show student name, enrollment date, GPA, and rank.



select 
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    DENSE_RANK() over (
        partition by enrollment_date 
        order by gpa DESC
    ) as cohort_rank
from students
order by enrollment_date , cohort_rank;
-- chose DENSE_RANK over RANK because DENSE_RANK doesnt skip numbers after a tie. if two
-- students share rank 1, RANK would make the next one rank 3, DENSE_RANK makes it rank 2.
-- PARTITION BY enrollment_date resets the rank counter for each distinct date so students
-- are only competing against others in the same enrollment cohort not the entire table.
-- the outer ORDER BY sorts the final output by date first then by rank within each date.

