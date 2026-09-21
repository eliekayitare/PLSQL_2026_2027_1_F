--Section A
--A1.Lists the first name, last name, and email of all students with a GPA of 3.5 or higher, ordered from highest to lowest GPA.
select first_name,last_name,email,gpa from students where gpa >= 3.5 order by gpa desc; 
--A2. Lists all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor. 
select course_name,course_code,instructor from courses where department like'Computer Science' and credits= 4 ;
--A3 a report of every student's name and a new column standing that shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0. 
select first_name ,last_name , case when gpa>=3.7 then 'Honors' when gpa between 3.0 and 3.69 then 'Good'  else 'probation' end as gpa_level  from students;
--A4 List all students whose email domain is email.com and who enrolled on or after 1JAN-2024, showing name and enrollment date, sorted by enrollment date.
select first_name ,last_name,enrollment_date from students where email like '%email.com' and enrollment_date >= date '2024-01-01' order by enrollment_date ;

--Section B
--B1.show the department name and the average salary of its employees, rounded to 2 decimal places. Order by average salary descending.
select department, ROUND(AVG(salary),2) as average_salary  from employees group by department order by average_salary desc; 
--B2.Show each course's course name and how many students are enrolled in it,Order by enrollment count descending.
select c.course_name ,COUNT(e.enrollment_id) as enrollment_count from courses c left join enrollments e ON c.course_id = e.course_id
group by c.course_name order by enrollment_count desc;
--B3.list only the courses that have more than 5 enrollments.
select c.course_name ,COUNT(e.enrollment_id) as enrollment_count from courses c left join enrollments e on c.course_id = e.course_id 
group by c.course_name HAVING COUNT(e.enrollment_id) > 5 ;
--B4.show  full name and  average score across all  enrollments, but only include students who have at least one enrollment with a non-NULL score
select s.first_name ||' '|| s.last_name as full_name , ROUND(AVG(e.score),1) as average_score from students s join enrollments e
on s.student_id = e.student_id group by s.first_name ,s.last_name HAVING COUNT(e.score) >= 1;
--B5. the highest, lowest, and average GPA across all students in a single query, each in its own labeled column.
select MAX(gpa) as max_gpa  ,MIN(gpa) as min_gpa ,AVG(gpa) as average_gpa from students; 

--Section C
--C1. List each enrollment as: student full name, course name, and grade. For all enrollments, using an inner join across the three relevant tables.
select s.first_name ||' '|| s.last_name as full_name ,c.course_name ,e.grade from students s inner join enrollments e
on s.student_id = e.student_id inner join courses c on e.course_id = c.course_id;
--C2. List every course together with the department's budget for the department that offers it
select c.course_name ,d.department_name ,d.budget from courses c left join departments d on c.department = d.department_name;
--C3.list every employee's name next to their manager's name.
select e.first_name||' '|| e.last_name as employee_name ,case 
when m.employee_id IS NULL THEN 'No manager' else m.first_name||' '|| m.last_name end as manager_name from employees e
left join employees m on e.manager_id = m.employee_id;
--C4.List all students who have no enrollments at all 
select s.first_name||' '|| s.last_name as full_name from students s left join enrollments e on s.student_id = e.student_id
where e.student_id IS NULL;
--C5. List every department along with the name of its manager ,and the number of employees in that department
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
    ON d.manager_id = m.employee_id
LEFT JOIN employees e
    ON d.department_name = e.department
GROUP BY d.department_name, m.first_name, m.last_name;







