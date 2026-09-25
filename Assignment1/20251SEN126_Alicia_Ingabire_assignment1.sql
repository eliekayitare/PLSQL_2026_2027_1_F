-- list of names and emails of students with a gpa of 3.5 or higher, ordered by gpa in descending order
select first_name,last_name,email FROM STUDENTS where gpa>=3.5 order by gpa desc;
--list of courses in the computer science department that have 4 credits, including the course name, course code, and instructor
select course_name,course_code,instructor FROM COURSEs Where department='Computer Science' and credits=4;
--a report of every student's name and a new column standing that shows honors for gpa that is greater that 3.7, good for gpa btn 3.0 and 3.69, and probation for anything
select first_name, last_name, case WHEN gpa>3.7 THEN 'honours'WHEN gpa between 3.0 and 3.69 THEN 'good' else 'probation' END GPA_LEVEL FROM STUDENTS;
--list of students who have a .com email address and enrolled after January 1, 2024, including their first and last names
select first_name,last_name FROM STUDENTS where email LIKE '%.com%' AND enrollment_date>= DATE '2024-1-1';

--list of departments and the average salary of employees in each department, rounded to two decimal places, ordered by average salary in descending order
select department ,Round(AVG(salary),2) as average_salary 
FROM EMPLOYEES GROUP BY department ORDER BY average_salary desc;
--show the number of students enrolled in each course, including the course name and the count of students, ordered by the count in descending order
select c.course_name, count(e.student_id) as enrollment_count
 FROM COURSES c left join enrollments e on e.course_id = c.course_id group by c.course_id,c.course_name
  order by enrollment_count desc;
  --list only the courses that have more than 5 enrollments using having.
  select c.course_name, count(e.student_id) as enrollment_count
   FROM COURSES c  join enrollments e on e.course_id = c.course_id group by c.course_id,c.course_name
    HAVING  COUNT(e.student_id)>5;
    --show full names of students and their average score, rounded to one decimal place, for students who have a score in the enrollments table, ordered by average score in descending order
    select s.first_name ||' '|| s.last_name as full_name, ROUND(AVG(e.score),1) as average_score
     FROM STUDENTS s join enrollments e on s.student_id = e.student_id Where e.score is not null
    GROUP BY s.student_id,s.first_name,s.last_name;

    --the highest score in the enrollments table, including the student's full name and the course name
     select MAX(gpa) AS highest_gpa, 
    MIN(gpa) AS lowest_gpa, 
    ROUND(AVG(gpa),2) AS average_gpa
    FROM students;
    --list all enrollments by their names,course and grade using inner join across all relevant 3 tables
     select s.first_name ||' '|| s.last_name AS full_name, c.course_name, e.grade
    FROM enrollments e
    INNER JOIN students s ON e.student_id = s.student_id
    INNER JOIN courses c ON e.course_id = c.course_id;
    -- list of every course together with the department's budget for the department that offers it include courses even if no matching department found
     select c.course_name,c.department,d.budget
    FROM courses c
    LEFT JOIN departments d
    ON c.department= d.department_name
    ORDER BY c.course_name;
    -- list every employee's name along with their manager's name for employees with no manager, show no manager instead of null
    select e.first_name || ' '|| e.last_name as employee,case  when e.manager_id is  null then 'no manager'
    ELSE m.first_name || ' '|| m.last_name end as manager
    FROM employees  e 
    LEFT JOIN  employees m 
    ON e.manager_id = m.employee_id;
    
    -- list of students who do not enrollment at all and filter for the missing side
    select s.first_name,s.last_name
     FROM students s
     LEFT JOIN enrollments e
     ON s.student_id=e.student_id
     WHERE e.student_id IS NULL;
   -- list every course whose average enrollment score is above the overall average score across all enrollments
   select c.course_name from courses c 
   where( select avg(score) from enrollments e 
   where e.course_id= c.course_id) > ( select avg(score) from enrollments);

   --Find the employee(s) with the highest salary in their own department, using a correlated subquery

   select e.first_name, e.last_name from employees e 
   where e.salary = ( select max(e2.salary) from employees e2 
   where e2.department=e.department);
   --list the names of courses that have never had a single enrollment using IN with subquery



   select course_name from courses where course_id NOT IN ( select course_id from enrollments);
--an UPDATE statement that raises the salary of every employee in the engineering department by 5%

   UPDATE employees
    SET salary= salary*1.05
    WHERE department='Engineering';
-- a DELETE statement that removes all enrollments with status = 'Active' and a grade of c and a score below 73

 SELECT * FROM enrollments
    WHERE status = 'Active'
    AND grade = 'C'
    AND score<73;
    DELETE FROM enrollments
    WHERE status = 'Active'
    AND grade = 'C'
    AND score<73;
    --. Create a view called honor_roll that shows the full name, GPA, and enrollment date of every student with a gpa of 3.7 or above, ordered by gpa descending


     CREATE OR REPLACE VIEW honor_roll AS
    SELECT first_name||' '||last_name AS full_name,gpa,enrollment_date FROM students
    WHERE gpa>=3.7
    ORDER BY gpa DESC;
     
-- rank students by gpa within their own enrollment cohort (group by enrollment_date, treating each distinct date as a cohort 

    select s.first_name || ' ' || s.last_name as student_name, s.enrollment_date,s.gpa,(select count(*) + 1
     from students s2 where s2.enrollment_date = s.enrollment_date and s2.gpa > s.gpa) as gpa_rank 
     from students s order by s.enrollment_date, gpa_rank;



    

