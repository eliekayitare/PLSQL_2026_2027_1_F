-- Section A : Filtering, Sorting and Expressions.

-- A1: Selecting students with GPA >= 3.5 ordered by GPA descending.
select first_name,last_name,email from students where gpa>=3.5 order by gpa desc;

-- A2: Selecting course name, code, and instructor for 4-credit CS courses.
select course_name, course_code, instructor from courses 
where department = 'Computer Science' and credits = 4;


-- A3: Using CASE statement to assign academic standing based on GPA.
select first_name, last_name, gpa,
           case 
           when gpa >= 3.7 then 'Honors'
           when gpa between 3.0 and 3.69 then 'Good'
           else 'Probation'
       end as standing
from students;


-- A4: Filtering students with email domain 'email.com' enrolled on or after 1-JAN-2024.
select first_name, last_name, enrollment_date
from students
where email like '%email.com'
  and enrollment_date >= to_date('2024-01-01', 'YYYY-MM-DD')
order by enrollment_date asc;




-- Section B : Aggregation and Grouping 

-- B1: Department_name and rounded employee average salary, ordered by avg_salary descending of its employees
select d.department_name, round(avg(e.salary), 2) as avg_salary
from departments d
left join employees e on d.department_name = e.department
group by d.department_name
order by avg_salary desc;

-- B2: Course_name and student enrollment count per course, including courses with zero enrollments, ordered enrollment_count descending
select c.course_name, COUNT(e.student_id) as enrollment_count
from courses c
left join enrollments e ON c.course_id = e.course_id
group by c.course_id, c.course_name
order by enrollment_count desc;

-- B3: Courses with more than 5 enrollments using HAVING
select c.course_name, COUNT(e.student_id) as enrollment_count
from courses c
join enrollments e on c.course_id = e.course_id
group by c.course_id, c.course_name
having count(e.student_id) > 5
order by enrollment_count desc;

-- B4: concatenating Student's first_name and last_name as full name and rounded average score to one decimal place (excluding NULL scores)
select s.first_name || ' ' || s.last_name as full_name, 
       round(avg(e.score), 1) as avg_score
from students s
join enrollments e on s.student_id = e.student_id
group by s.student_id, s.first_name, s.last_name
having count(e.score) > 0;

-- B5: Highest, lowest, and average GPA across all students in a single query
select max(gpa) as highest_gpa, 
       min(gpa) as lowest_gpa, 
       round(avg(gpa), 2) as average_gpa
from students;




-- Section C : Joins 

-- C1: List of enrollment showing student full name, course name, and grade using inner joins across three tables
select s.first_name || ' ' || s.last_name as student_full_name, 
c.course_name, e.grade
from students s
join enrollments e on s.student_id = e.student_id
join courses c on e.course_id = c.course_id;

-- C2: Every course with its department budget, including courses with no matching department
select c.course_name, d.budget from courses c
left join departments d on c.department = d.department_name;

-- C3: Employee self-join listing employee name and manager name, showing 'No Manager' instead of(for) NULLs
select e1.first_name || ' ' || e1.last_name as employee_name,
NVL(e2.first_name || ' ' || e2.last_name, 'No Manager') as manager_name
from employees e1
left join employees e2 on e1.manager_id = e2.employee_id;

-- C4: Students who have no enrollments using a left join and filter the missing side
select s.student_id, s.first_name, s.last_name
from students s
left join enrollments e on s.student_id = e.student_id
where e.student_id is null;

-- C5: Department name, manager name, and employee count (one row per department)
select d.department_name, 
m.first_name || ' ' || m.last_name as manager_name,
count(e.employee_id) as employee_count
from departments d
left join employees m on d.manager_id = m.employee_id
left join employees e on d.department_name = e.department
group by d.department_name, m.first_name, m.last_name;




-- Section D : Subqueries

-- D1: Names of students enrolled in 'PL/SQL Programming' (CS202) using subqueries instead of joins
select first_name, last_name from students 
where student_id IN (select student_id from enrollments 
where course_id in (select course_id from courses 
where course_code = 'CS202'));

-- D2: Courses whose average enrollment score is above the overall average score using a correlated subquery
select c.course_name from courses c 
where (select avg(e.score) from enrollments e 
where e.course_id = c.course_id) > (select avg(score) 
from enrollments);

-- D3: Employee(s) with the highest salary in their own department using a correlated subquery
select first_name, last_name, department, salary 
from employees e1 
where salary = (select max(salary) from employees e2 
where e2.department = e1.department);

-- D4: Names of courses that have never had a single enrollment using IN with a subquery
select course_name from courses 
where course_id not in (select course_id 
from enrollments);



-- Section E : Data Definition and Manipulation

-- E1: Add advisor_id column referencing employees table
alter table students 
add advisor_id number references employees(employee_id);

-- E2: Update salaries for all employees in the 'Engineering' department by 5%
update employees 
set salary = salary * 1.05 
where department = 'Engineering';

-- E3 (Part 1): Equivalent SELECT statement to confirm which would be affected before deletion
select * 
from enrollments 
where status = 'Active' 
and grade = 'C' 
and score < 73;

-- E3 (Part 2): DELETE statement removing matching enrollments
delete from enrollments 
where status = 'Active' 
and grade = 'C' 
and score < 73;

-- E4 (Part 1): Create a view for honor roll students (GPA >= 3.7) ordered by GPA descending
create view honor_roll as 
select first_name || ' ' || last_name as full_name, gpa, enrollment_date 
from students 
where gpa >= 3.7 
order by gpa desc;

-- E4 (Part 2): Query to check the honor_roll view
select * from honor_roll;


--SECTION F : BONUS
-- F1: Rank students by GPA within their enrollment date cohort using a window function
select first_name || ' ' || last_name as student_name, 
enrollment_date, gpa, 
rank() over (partition by enrollment_date order by gpa desc) as cohort_rank
from students;