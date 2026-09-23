-- ATETE SIMBI ALIYAH SAMUELLA
--id:29538
--assignement 1 (pl&sql)


-- A1: query that shows the names and email of all  students that  has gpa which is greater than or equal too 3.5 and ordered start from the highest to lowest:
select first_name,last_name,email from students where gpa>=3.5 order by gpa desc;
-- A2: -- A2 List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor
select course_name,course_code,instructor from courses where department = 'Computer Science' and credits =4;
--A3:
select first_name,last_name,gpa, case when gpa >=3.7 then 'honors' when gpa>=3.0 then 'good' else 'probation' end as standing from students;
--A4:
select first_name ,last_name , enrollment_date from students where email like 
'%email.com' and  enrollment_date >=date '2024-01-01' order by enrollment_date desc ;

--B1:
select department,ROUND(avg(salary),2) AS average_salary  from employees group by department order by  average_salary  DESC ;
--B2:
select c.course_name,COUNT(e.course_id) AS enrollment_count from courses c LEFT JOIN enrollments e ON c.course_id = e.course_id GROUP BY c.course_name ORDER BY COUNT(e.course_id) DESC;
--B3:
select c.course_name,COUNT(*) AS total_students from courses c JOIN enrollments e ON c.course_id = e.course_id GROUP BY c.course_name HAVING COUNT(*) > 5;
--B4:
select s.first_name || ' ' || s.last_name AS full_name,ROUND(AVG(e.score), 1) AS average_score from students s JOIN enrollments e ON s.student_id = e.student_id WHERE e.score IS NOT NULL GROUP BY s.first_name, s.last_name;
--B5:
select MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa,round(AVG(gpa),1) AS average_gpa from students GROUP BY 1;

--C1:
select s.first_name || ' ' || s.last_name AS full_name, c.course_name, e.grade from enrollments e JOIN students s ON e.student_id = s.student_id JOIN courses c ON e.course_id = c.course_id;
--C2:
select c.course_name,d.budget from departments d RIGHT JOIN courses c ON c.department = d.department_name;
--C3:
select e.first_name || ' ' || e.last_name AS employee_name, NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
from employees e LEFT JOIN employees m ON e.manager_id = m.employee_id;
--C4:
select s.first_name as First_Name, s.last_name as Last_Name, s.email as Email FROM students s LEFT JOIN enrollments e on s.student_id = e.student_id WHERE e.student_id IS NULL;
--C5:
select d.department_name,m.first_name || ' ' || m.last_name AS manager_name,COUNT(e.employee_id) AS employee_count FROM departments d LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department GROUP BY d.department_name,m.first_name, m.last_name;

--D1:
select  s.first_name,s.last_name from students s where s.student_id IN (select e.student_id from enrollments e where e.course_id = (select c.course_id from courses c WHERE c.course_code = 'CS202'));
--D2:
select c.course_name from courses c where (select AVG(e.score)from enrollments e where e.course_id = c.course_id) > (select AVG(score)from enrollments);
--D3:
select e.first_name || ' ' || e.last_name as Employee_name, e.salary as Salary, e.department as Department FROM employees e
where e.salary = ( select MAX(e2.salary) from employees e2  where e2.department = e.department);
--D4:
select course_name from courses where course_id IN (select course_id from courses minus select course_id from enrollments);

--E1: 
alter table students add (advisor_id number, CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id)references employees(employee_id));
--E2:
update employees set salary = salary * 0.05 where department = 'Engineering';
--E3:
select *from enrollments where status = 'Active'and grade = 'C'and score < 73;
delete from  enrollments where status = 'Active'and grade = 'C'and score < 73;
--E4:
CREATE VIEW honor_roll AS select first_name || ' ' || last_name AS full_name,gpa,enrollment_date from students where gpa >= 3.7 ORDER BY gpa DESC;
select *from honor_roll;
--F1:
select first_name, last_name, gpa, enrollment_date, RANK() OVER ( PARTITION BY enrollment_date order BY GPA DESC) as gpa_rank from students ORDER BY enrollment_date, gpa_rank desc;



