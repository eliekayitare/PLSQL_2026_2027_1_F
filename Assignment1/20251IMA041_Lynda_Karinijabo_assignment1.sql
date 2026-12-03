-- names and the gpa 
select first_name,last_name,email FROM STUDENTS where gpa>=3.5 order by gpa desc;
-- all courses tat carry 4 credits and have computer science 
select course_name,course_code,instructor FROM COURSEs Where department='Computer Science' and credits=4;
--  names of students and their gpa levels 
select first_name, last_name,case WHEN gpa>3.7 THEN 'honours' WHEN gpa between 3.0 and 3.69 THEN 'good' else 'probation' END GPA_LEVEL FROM STUDENTs;
--  students who has e.mail in their name s
select first_name,last_name FROM STUDENTS where email LIKE '%.com%' AND enrollment_date>= DATE '2024-1-1';
-- average salary of each department 
select department ,Round(AVG(salary),2) as average_salary FROM EMPLOYEES GROUP BY department ORDER BY average_salary desc;
-- courses and their enrollment number
select c.course_name, count(e.student_id) as enrollment_count FROM COURSES c left join enrollments e on e.course_id = c.course_id group by c.course_id,c.course_name order by enrollment_count desc;
--  courses that have more than 5 enrollments.
select c.course_name, count(e.student_id) as enrollment_count FROM COURSES c  join enrollments e on e.course_id = c.course_id group by c.course_id,c.course_name HAVING  COUNT(e.student_id)>5;
-- name and  average score across all their enrollments, 
select s.first_name ||' '|| s.last_name as full_name, ROUND(AVG(e.score),1) as average_score FROM STUDENTS s join enrollments e on s.student_id = e.student_id Where e.score is not null Group by s.student_id,s.first_name,s.last_name; 
-- highest, lowest, and average GPA across all students 
select MAX(gpa) as highest_gpa, MIN(gpa) as lowest_gpa, ROUND(AVG(GPA),2) as average_gpa FROM STUDENTS;
-- course _name and the budget 
select c.*,d.budget FROM courses c LEFT JOIN departments d on c.department = department_name;
--  employee's name next to their manager's name. 
select e.first_name || ' '|| e.last_name as employee,case  when e.manager_id is  null then 'no manager' ELSE m.first_name || ' '|| m.last_name end as manager FROM employees  e LEFT JOIN  employees m ON e.manager_id = m.employee_id;
-- students without enrollment 
select s.* FROM STUDENTS s left join Enrollments e on s.student_id = e.student_id where e.student_id is null;
--department along with the name of its manager
select d.department_id, d. department_name as department_name,m.first_name || ' '|| m.last_name as manager_name, count(e.employee_id) as employee_count from departments d  left join employees m on m.employee_id = d.manager_id left join employees e on e.department =  d. department_name Group by d.department_id,d.department_name,m.first_name,m.last_name;
-- name of student who enrolled pl/sql 
select first_name, last_name from students where student_id IN( select student_id from enrollments where course_id IN (select course_id from courses where course_code= 'CS202'));
--course whose average enrollment_score is above the overall average score
select c.course_name from courses c where( select avg(score) from enrollments e where e.course_id= c.course_id) > ( select avg(score) from enrollments);
-- employees with highest salary in their own department 
select e.first_name, e.last_name from employees e where e.salary = ( select max(e2.salary) from employees e2 where e2.department=e.department);
-- names of course that have never had a single enrollment 
select course_name from courses where course_id NOT IN ( select course_id from enrollments);
-- add column advisor_id number to the stdents table 
ALTER TABLE students ADD advisor_id NUMBER(5);
-- update statement that increases the salary of all employees in the engineering department by 5%
UPDATE employees  SET salary= salary*1.05 WHERE department='Engineering';
-- delete statement that removes all enrollment  with status 
 SELECT * FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score<73; DELETE FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score<73;
 --create view called honor _roll that shows full names , GPA
 CREATE OR REPLACE VIEW honor_roll AS SELECT first_name||' '||last_name AS full_name,gpa,enrollment_date FROM students WHERE gpa>=3.7 ORDER BY gpa DESC;
 --rank or dense ,rank students by gpa 
 select s.first_name || ' ' || s.last_name as student_name, s.enrollment_date,s.gpa,(select count(*) + 1 from students s2 where s2.enrollment_date = s.enrollment_date and s2.gpa > s.gpa) as gpa_rank from students s order by s.enrollment_date, gpa_rank;
    