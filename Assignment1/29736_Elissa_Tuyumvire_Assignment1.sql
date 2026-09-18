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