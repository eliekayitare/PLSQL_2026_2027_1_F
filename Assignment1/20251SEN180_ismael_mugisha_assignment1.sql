-- a1, list students with gpa of 3.5 or higher,
-- order from the highest gpa to the lowest gpa.

select first_name, last_name, email
from lecturer.students
where gpa >= 3.5
order by gpa desc;

-- a2 list courses in the computer science department
-- that carry 4 credits, showing course name and course code and instructor.

select course_name, course_code, instructor
from lecturer.courses
where department = 'Computer Science'
and credits = 4;

-- a3 classify each students academic standing based on gpa.
-- gpa greater than 3.7 is honors and gpa from 3.0 to 3.69 is good
-- and gpa below 3.0 is probation.

select first_name,
last_name,
case
when gpa >= 3.7 then 'Honors'
when gpa >= 3.0 then 'Good'
else 'Probation'
end as standing
from lecturer.students;

-- a4, list students whose email domain is email.com
-- and whose enrollment date is on or after january 1, 2024.
-- results are sorted by enrollment date.

select first_name,
last_name,
enrollment_date
from lecturer.students
where email like '%@email.com'
and enrollment_date >= date '2024-01-01'
order by enrollment_date;

-- b1 calculate the average salary for each department,
-- round the average to 2 decimal places,
-- and show the highest average salary first.

select department,
round(avg(salary), 2) as average_salary
from lecturer.employees
group by department
order by average_salary desc;

-- b2, count the number of students enrolled in each course.
-- left join ensures that courses with zero enrollments are included.

select c.course_name,
count(e.student_id) as enrollment_count
from lecturer.courses c
left join lecturer.enrollments e
on c.course_id = e.course_id
group by c.course_name
order by enrollment_count desc;

-- b3 find courses with more than 5 enrolled students.
-- groupby counts enrollments for each course,
-- and having filters groups with more than 5 enrollments.

select c.course_name,
count(e.student_id) as enrollment_count
from lecturer.courses c
join lecturer.enrollments e
on c.course_id = e.course_id
group by c.course_name
having count(e.student_id) > 5;

-- b4: calculate each student's average score across all enrollments.
-- only students with at least one non-null score are included.
-- the average score is rounded to 1 decimal place.

select s.first_name || ' ' || s.last_name as full_name,
round(avg(e.score), 1) as average_score
from lecturer.students s
join lecturer.enrollments e
on s.student_id = e.student_id
where e.score is not null
group by s.first_name, s.last_name;

-- b4 schema correction: add the score column required by
-- the original database setup and assignment.
alter table lecturer.enrollments
add (score number(5,2));

-- verify that score was added successfully to enrollments.
select column_id,
column_name,
data_type,
data_precision,
data_scale
from all_tab_columns
where owner = 'LECTURER'
and table_name = 'ENROLLMENTS'
order by column_id;

-- b4: display each student's full name and average score,
-- rounded to 1 decimal place. only students with at least
-- one non-null score are included.
-----------------------------------

-- error encountered:
-- our first query produced:
-- ora-00904: "e"."score": invalid identifier
---------------------------------------------

-- reason:
-- the existing enrollments table did not have a score column,
-- even though score was required by the assignment and was
-- present in the original database setup script.
-------------------------------------------------

-- solution:
-- we added the missing score column to enrollments and then
-- restored the documented score values from the original setup.
-- we did not invent scores for records that had no documented score.

select s.first_name || ' ' || s.last_name as full_name,
round(avg(e.score), 1) as average_score
from lecturer.students s
join lecturer.enrollments e
on s.student_id = e.student_id
where e.score is not null
group by s.first_name, s.last_name;

-- b5: find the highest, lowest, and average gpa
-- for all students in one query.

select max(gpa) as highest_gpa,
min(gpa) as lowest_gpa,
round(avg(gpa), 2) as average_gpa
from lecturer.students;

-- c1: display each enrollment with the student's full name,
-- course name, and grade using inner joins between
-- students, enrollments, and courses.

select s.first_name || ' ' || s.last_name as full_name,
c.course_name,
e.grade
from lecturer.students s
inner join lecturer.enrollments e
on s.student_id = e.student_id
inner join lecturer.courses c
on e.course_id = c.course_id;

-- c2: display every course and its department budget.
-- left join keeps courses even when no matching department exists.

select c.course_name,
d.department_name,
d.budget
from lecturer.courses c
left join lecturer.departments d
on c.department = d.department_name;

-- c3: display each employee alongside their manager.
-- employees without a manager are shown as 'No Manager'.

select e.first_name || ' ' || e.last_name as employee_name,
nvl(m.first_name || ' ' || m.last_name, 'No Manager') as manager_name
from lecturer.employees e
left join lecturer.employees m
on e.manager_id = m.employee_id;

-- c4: list students who have no enrollments.
-- left join keeps all students, and the null check
-- identifies students without a matching enrollment.

select s.first_name,
s.last_name,
s.email
from lecturer.students s
left join lecturer.enrollments e
on s.student_id = e.student_id
where e.student_id is null;

-- c5: list each department with its manager's name
-- and the number of employees in that department.

select d.department_name,
nvl(e.first_name || ' ' || e.last_name, 'No Manager') as manager_name,
count(emp.employee_id) as employee_count
from lecturer.departments d
left join lecturer.employees e
on d.manager_id = e.employee_id
left join lecturer.employees emp
on d.department_name = emp.department
group by d.department_name,
e.first_name,
e.last_name;

-- d1: list students enrolled in the course with course code cs202.
-- a subquery finds the course id for cs202.

select first_name,
last_name,
email
from lecturer.students
where student_id in (
select student_id
from lecturer.enrollments
where course_id = (
select course_id
from lecturer.courses
where course_code = 'CS202'
)
);

-- d2: find courses whose average enrollment score
-- is greater than the overall average enrollment score.
-- the inner query is correlated to the current course.

select c.course_name
from lecturer.courses c
where (
select avg(e.score)
from lecturer.enrollments e
where e.course_id = c.course_id
and e.score is not null
) > (
select avg(score)
from lecturer.enrollments
where score is not null
);

-- d3: find employees whose salary is the highest
-- within their own department.
-- the subquery compares each employee's salary
-- with the maximum salary in that employee's department.

select e.first_name,
e.last_name,
e.salary,
e.department
from lecturer.employees e
where e.salary = (
select max(e2.salary)
from lecturer.employees e2
where e2.department = e.department
);

-- d4: find course names that have no enrollments.
-- the subquery returns all course ids that appear in enrollments.
-- not in identifies courses whose ids are not in that list.

select course_name
from lecturer.courses
where course_id not in (
select course_id
from lecturer.enrollments
);

-- e1: add an advisor_id column to the students table.

alter table lecturer.students
add advisor_id number;

-- e1: add a foreign key so each advisor_id
-- references an employee_id in the employees table.

alter table lecturer.students
add constraint fk_student_advisor
foreign key (advisor_id)
references lecturer.employees(employee_id);

-- e2: increase salaries by 5% for employees
-- in the engineering department.

update lecturer.employees
set salary = salary * 1.05
where department = 'Engineering';

-- verify the updated engineering employee salaries.

select first_name,
last_name,
salary,
department
from lecturer.employees
where department = 'Engineering';

-- e3: preview the enrollments that meet all deletion conditions.
-- these rows must be checked before performing the delete.

select *
from lecturer.enrollments
where status = 'Active'
and grade = 'C'
and score < 73;

-- e4: create the honor_roll view for students
-- with a gpa of 3.7 or higher.

create or replace view honor_roll as
select first_name || ' ' || last_name as full_name,
gpa,
enrollment_date
from lecturer.students
where gpa >= 3.7;

-- e4: display the honor roll ordered by gpa from highest to lowest.

select *
from honor_roll
order by gpa desc;

-- e4: check whether the honor_roll view exists.

select view_name
from user_views
where view_name = 'HONOR_ROLL';

-- e4: create the honor_roll view for students
-- with a gpa of 3.7 or higher.

create or replace view lecturer.honor_roll as
select first_name || ' ' || last_name as full_name,
gpa,
enrollment_date
from lecturer.students
where gpa >= 3.7;

-- e4: display the honor roll ordered by gpa from highest to lowest.

select *
from lecturer.honor_roll
order by gpa desc;

-- f1 bonus: rank students by gpa within each enrollment-date cohort.
-- students with the same enrollment date are ranked together,
-- with the highest gpa receiving rank 1.

select first_name,
last_name,
gpa,
enrollment_date,
rank() over (
partition by enrollment_date
order by gpa desc
) as gpa_rank
from lecturer.students
order by enrollment_date,
gpa_rank;
