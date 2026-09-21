--- Section A: Filtering, Sorting and Expressions.

--A1: Select first_name, last_name, and email with GPA > 3.5 ordered by GPA descending.
select first_name, last_name, email
from STUDENTS
where gpa >= 3.5
order by gpa desc;

--A2: Select course_name, course_code, and instructor for CS courses with 4 credits.
select course_name, course_code, instructor
from courses 
where department = 'Computer Science' and credits = 4;

--A3: Combine full name and categorize standing using CASE
select first_name || ' ' || last_name as full_name,
       CASE 
            when gpa >= 3.7 then 'Honor'
            when  gpa < 3.7 and gpa >= 3.0 then 'Good'
            when gpa < 3.0 then 'Probation'
       END AS standing
from students;

--A4: Retrieve names and enrollment dates after 2024-01-01 with domain @email.com.
select first_name || ' ' || last_name as student_name, enrollment_date
from students
where enrollment_date >= DATE '2024-01-01' and email like '%@email.com' 
order by enrollment_date asc;

--- Section B: Aggregation and Grouping.

-- B1: Department names and rounded average salary ordered descending.
select department, ROUND(AVG(salary),2) as average_salary_per_department
from employees
GROUP BY department
order by AVG(salary) desc;

-- B2: Total enrollments per course including un-enrolled courses.
select c.course_name,
       count(e.COURSE_ID) as enrollment_count
from courses c
left join enrollments e
      on c.course_id = e.course_id
group by c.course_name, c.course_id
order by enrollment_count desc;


--B3: Courses with enrollment count strictly greater than 5

select c.course_name, count(e.course_id) as enrollment_count
from courses c
left join enrollments e
    on c.course_id = e.course_id
group by c.course_name, c.course_id
having count(e.course_id)> 5
order by enrollment_count desc;

-- B4: Students with at least one enrollment and their rounded average score
select s.first_name || ' ' || s.last_name as full_name,
        ROUND(AVG(e.score),1) as average_score
from students s
inner join enrollments e
    on s.student_id = e.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name;


-- B5: Highest, average, and lowest GPA across all students
select 
    MAX(gpa) as highest,
    AVG(gpa) as average,
    MIN(gpa) as lowest
from students;

-- Section C: Joins

-- C1: Full name, course name, and grade across three tables
select s.first_name || ' ' || s.last_name as full_name, e.grade, c.course_name
from students s
    inner join enrollments e
        on s.student_id = e.student_id
    inner join courses c
        on e.course_id = c.course_id;

-- C2: All courses and department budget (including courses with no matching department budget).

select c.course_name, d.budget
from courses c
    left join departments d
        on c.department = d.department_name;

-- C3: Self-join to display employee full name and manager name (or 'No Manager').

SELECT e.first_name || ' ' || e.last_name AS full_name,
       CASE
           WHEN e.manager_id IS NULL THEN 'No Manager'
           ELSE i.first_name || ' ' || i.last_name
       END AS manager
FROM employees e
LEFT JOIN employees i
    ON e.manager_id = i.employee_id;

-- C4: Students with no enrollments

select s.student_id,
s.first_name || ' ' || s.last_name AS student_name
from students s
left join enrollments e
on s.student_id = e.student_id
where e.enrollment_id is null;

-- C5: Every department, its manager name, and total employee count.

select d.department_name,
m.first_name || ' ' || m.last_name AS manager_name,
COUNT(e.employee_id) AS employee_count
from departments d
left join employees m
on d.manager_id = m.employee_id
left join employees e
on e.department = d.department_name
group by d.department_name, m.first_name, m.last_name;

-- Section D: Subqueries

-- D1: Students enrolled in course code CS202.
select first_name || ' ' || last_name as full_name 
from students
where student_id in (
    select student_id 
    from enrollments 
    where course_id = (
          select course_id 
          from courses 
          where course_code = 'CS202'
        )
);

-- D2: Courses whose average score exceeds the overall average score.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e1.score)
    FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
);

-- D3: Highest paid employee within their respective department.

select e.first_name || ' ' || e.last_name AS full_name,e.salary, e.department
from employees e
where e.salary = (
    select MAX(e2.salary)
    from employees e2
    where e2.department = e.department
);

-- D4: Courses with zero enrollments (NULL-safe subquery).
select course_name
from courses
where course_id not in (
    select course_id 
    from enrollments
);

-- Section E: Data Definition and Manipulation

--E1: Add advisor_id referencing employees(employee_id).

alter table students add (
    advisor_id NUMBER, constraint fk_student_advisor
    foreign key (advisor_id) references employees(employee_id)
);

--E2: 5% salary increase for employees in Engineering

update employees 
set salary = salary * 1.05
where department = 'Engineering'

-- E3: Remove Active enrollments with grade C and score below 73.

select * 
from enrollments 
where status = 'Active' and grade = 'C' and score < 73

delete from enrollments
where status = 'Active'
 and grade = 'C' 
 and score < 73;

-- E4: Create view for students with GPA >= 3.7.

create view honor_roll as
select first_name || ' ' || last_name as full_name, GPA, enrollment_date
from students
where gpa >= 3.7
order by gpa asc;

select * 
from honor_roll;

-- SECTION F
-- F1: Rank students by GPA within each enrollment date partition
select
    first_name || ' ' || last_name AS full_name,
    enrollment_date,
    gpa,
    RANK() OVER (
        PARTITION BY enrollment_date
        ORDER BY gpa DESC
    ) AS gpa_rank
from students;

