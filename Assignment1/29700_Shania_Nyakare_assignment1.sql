-- SECTION A
--Filtering, Sorting, and Expressions 

--A1
select first_name, last_name, email from students
 where gpa > = 3.5 order by gpa desc;

--A2
 select course_name, course_code, instructor from courses
 where department = 'Computer Science' and credits = 4;

--A3
 select first_name, last_name,
  case 
   when gpa >= 3.7 then
    'Honors'
   when gpa >= 3.0 and gpa < 3.69 then
    'Good '
   when gpa < 3.0 then
    'Probation'
  end as Standing
 from students;

--A4
select first_name || '  ' || last_name as Names, enrollment_date from students
where email like '%email.com' and enrollment_date >= DATE '2024-01-01'
order by enrollment_date;


--SECTION B
--Aggregation and Grouping 


--B1
SELECT d.department_name, round(avg(e.salary), 2) as average_salary from departments d
join employees e on e.department = d.department_name
group by d.department_name
order by average_salary desc; 

--B2
SELECT c.course_name, count(e.student_id) as enrollment_count from courses c
left join enrollments e on e.course_id = c.course_id
group by c.course_id, c.course_name
order by enrollment_count desc;

