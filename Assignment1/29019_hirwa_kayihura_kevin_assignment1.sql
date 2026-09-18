-- ================================================================================================================================

--                                                         SECTION A

-- ================================================================================================================================

-- A1) List the first name, last name, and email of all students with a GPA of 3.5 or higher, ordered from highest to lowest GPA
select first_name, last_name, email from students where gpa >= 3.5 ORDER BY gpa desc;


-- A2) List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor.
select course_name, course_code, instructor from courses 
where department = 'Computer Science' and credits = 4;


-- A3) Using CASE, produce a report of every student's name and a new column standing that
-- shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything
-- below 3.0.

select first_name || ' ' || last_name as student_name, 
    CASE 
        when gpa >= 3.7 THEN 'Honors' 
        when gpa >=3.0   THEN 'Good'
        else 'Probation'
    end as Standing
from students;

-- A4) List all students whose email domain is email.com and who enrolled on or after 1-
-- JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date
-- from STUDENTS, not ENROLLMENTS.)

select first_name || ' ' || last_name as name, enrollment_date from STUDENTS where ENROLLMENT_DATE >=DATE '2024-01-01' and email like '%email.com' order by ENROLLMENT_DATE;

-- ================================================================================================================================

--                                                         SECTION B

-- ================================================================================================================================

-- B1) For each department, show the department name and the average salary of its
-- employees, rounded to 2 decimal places. Order by average salary descending.
-- Round method is outside because we're rounding off the avg salary

select department, round(AVG(salary),2) as avg_salary from EMPLOYEES group by DEPARTMENT order by avg_salary desc;


-- B2) Show each course's course name and how many students are enrolled in it (count of
-- rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by
-- enrollment count descending.

-- select * from COURSES;

select courses.course_name, count(enrollments.enrollment_id) as enrolled_students from courses  
left join ENROLLMENTS
    on courses.course_id = enrollments.course_id group by courses.COURSE_NAME 
    order by enrolled_students desc;


-- B3) Using HAVING, list only the courses that have more than 5 enrollments.

select courses.course_name  from courses left join ENROLLMENTS
    on courses.course_id = enrollments.course_id  group by courses.COURSE_NAME 
    having count(enrollments.enrollment_id) >5 order by count(enrollments.enrollment_id) desc;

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


-- B5) Find the highest, lowest, and average GPA across all students in a single query, each
-- in its own labeled column.

-- select * from students;
select max(gpa) as highest, min(gpa) as lowest, avg(gpa) as avg_gpa from students;

-- ================================================================================================================================

--                                                         SECTION C

-- ================================================================================================================================


-- C1) List each enrollment as: student full name, course name, and grade. For all enrollments,
-- using an inner join across the three relevant tables.


select 
students.first_name || ' ' || students.last_name as full_name, courses.course_name, enrollments.grade from students 
    inner join enrollments on students.student_id = enrollments.student_id 
    inner join courses on enrollments.course_id = courses.course_id;

-- C2) List every course together with the department's budget for the department that offers
-- it (match on courses.department to departments.department_name). Include courses even if no
-- matching department budget is found.


select courses.course_name, departments.budget from courses 
left join departments on courses.department = departments.department_name;

select * from departments;


-- C3) Using a self-join on EMPLOYEES, list every employee's name next to their manager's
-- name. For employees with no manager, show 'No Manager' instead of NULL.



select emp.first_name || ' ' || emp.last_name as full_name, 
NVL(me.first_name, 'No Manager') as manager_name 
from employees emp left join employees me  on emp.manager_id = me.employee_id; 

select * from employees;

-- C4) List all students who have no enrollments at all (use a JOIN and filter for the missing
-- side; do not use a subquery here).


select students.first_name || ' ' || students.last_name as full_name from students 
left join enrollments on students.student_id = enrollments.student_id 
where enrollments.enrollment_date is null; 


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

-- D2) Using a correlated subquery, list every course whose average enrollment score is above
-- the overall average score across all enrollments.


SELECT course_name
FROM courses 
WHERE ( SELECT AVG(score) FROM enrollments  WHERE courses.course_id = enrollments.course_id) > (
    SELECT AVG(score)FROM enrollments
);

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

-- D4) Using IN with a subquery, list the names of courses that have never had a single
-- enrollment.



select course_name from courses where course_id not in (
    select course_id from enrollments 
);


-- ================================================================================================================================

--                                                         SECTION E

-- ================================================================================================================================

-- E1) Add a new column advisor_id NUMBER to the STUDENTS table, referencing
-- employees(employee_id). Write the ALTER TABLE statement (do not just describe it).

alter table students add advisor_id number references employees(employee_id);

-- E2) Write an UPDATE statement that raises the salary of every employee in the
-- "Engineering" department by 5%


update EMPLOYEES set salary = salary * 1.05 where department = 'Engineering';



-- E3) Write a DELETE statement that removes all enrollments with status = 'Active' and a
-- grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you
-- used to confirm which rows would be affected (include both in your submission).

select * from enrollments where status = 'Active' and grade = 'C' and score < 73;
delete from enrollments where status = 'Active' and grade = 'C' and score < 73;

-- E4) Create a view called honor_roll that shows the full name, GPA, and enrollment date of
-- every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single
-- SELECT * FROM honor_roll query that would be used to check it.

create view honor_roll as 
select first_name || ' ' || last_name as full_name, gpa, enrollment_date from students where gpa >= 3.7 order by gpa desc;

select * from honor_roll;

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





