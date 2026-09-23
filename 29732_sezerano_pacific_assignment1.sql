-- sezerano pacific 29732 
-- oracle query assiqnment1
--Section A filtering ,sorting and explession.
 
 -- A1: query all student has gpa from 3.5 up to, and ordered start from the highest one to lowest'
  select first_name, last_name, email 
  from students 
  where gpa >=3.5 order by gpa desc;
  
  -- A2 List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor
  select course_name, course_code, instructor 
  from courses where department= 'computer science' or credits = 4;
  
  -- A3: Using CASE, produce a report of every student's name and a new column standing that shows 'Honors' for GPA ≥ 3.7,
  --'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0.
  select first_name, last_name, gpa,
  case
  when gpa>=3.7 then 'Honors'
  when gpa <=3.69 and gpa >=3.0 then 'Good'
  when gpa <3.0 then 'Probation'
  else 'not in'
  end as student_gpa
  from students;
  
   --A4:  List all students whose email domain is email.com and who enrolled on or after 1JAN-2024, 
  --showing name and enrollment date, sorted by enrollment date.(Use enrollment_date from STUDENTS, not ENROLLMENTS.) 
  select first_name,last_name,enrollment_date
  from students where email like '%@email.com'
and enrollment_date > date'2024-01-01' order by enrollment_date asc;

---B1: For each department, show the department name and the average salary of its employees,
--rounded to 2 decimal places. Order by average salary descending
select d.department_name as department, round(avg(e.salary),2) as AVGsalary 
from departments d 
inner join employees e on d.department_name = e.department
group by d.department_name order by avg(e.salary) desc;

-- B2: Show each course's course name and how many students are enrolled in it (count of rows in ENROLLMENTS per course_id), 
--including courses with zero enrollments. Order by enrollment count descending.
select c.course_name as CourseName, count(e.course_id) as EnrollCount from courses c left join 
enrollments e on c.course_id = e.course_id group by c.course_name order by count(e.course_id) desc;

--B3  Using HAVING, list only the courses that have more than 5 enrollments
select c.course_name as CourseName, count(e.course_id) as EnrollCount from courses c inner join enrollments e 
on c.course_id = e.course_id group by c.course_name having count(e.course_id)>5 order by count(e.course_id) desc;

-- B4 or each student, show their full name and their average score across all their
--enrollments, but only include students who have at least one enrollment with a non-NULL score.
--Round the average to 1 decimal place.
select s.first_name,s.last_name as Fullname, round(avg(e.score),1) as AVGScore from students s inner join
enrollments e on s.student_id = e.student_id where e.score is not null group by s.first_name, s.last_name;

-- B5 Find the highest, lowest, and average GPA across all students in a single query, each
--in its own labeled column
select max(gpa) as Highest, min(gpa) as Lowest, round(avg(gpa),2)as AVG_GPA from students;


--- section C
-- c1 List each enrollment as: student full name, course name, and grade. For all enrollments,
--using an inner join across the three relevant tables
select s.first_name,s.last_name as Fullname, c.course_name as COurseName, e.grade as grade from students s 
inner join 
enrollments e on s.student_id = e.student_id inner join courses c on e.course_id = c.course_id;

--C2 List every course together with the department's budget for the department that offers
--it (match on courses.department to departments.department_name). Include courses even if no
--matching department budget is found.
select c.course_name as courseName, d.budget as budget
from courses c 
left join departments d on c.department = d.department_name;

-- C3 Using a self-join on EMPLOYEES, list every employee's name next to their manager's
--name. For employees with no manager, show 'No Manager' instead of NULL.
select e.first_name|| '' ||e.last_name as Fullname, COALESCE(m.first_name||' '|| m.last_name, 'No manager') as managerName 
from employees e left join employees m on e.manager_id = m.employee_id;

-- c4 List all students who have no enrollments at all (use a JOIN and filter for the missing
--side; do not use a subquery here)
SELECT s.first_name as FirstName, s.last_name as LastName, s.email as Email FROM students s
LEFT JOIN enrollments e on s.student_id = e.student_id WHERE e.student_id IS NULL;

-- c5 List every department along with the name of its manager (join
--DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in
--that department (from EMPLOYEES.department matching by name). One row per department
SELECT d.department_name as DepartmentName, COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') as ManagerName,
COUNT(e.employee_id) as EmployeeCount FROM departments d
LEFT JOIN 
employees m on d.manager_id = m.employee_id
LEFT JOIN 
employees e on e.department = d.department_name GROUP BY d.department_name,m.employee_id, m.first_name,
m.last_name ORDER BY d.department_name;


--- Section D 
-- D1  Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL
--Programming" (course code CS202).
SELECT first_name as FirstName, last_name as LastName FROM students WHERE student_id IN (
SELECT student_id FROM enrollments WHERE course_id = ( SELECT course_id FROM courses WHERE course_code = 'CS202'));

--D2 Using a correlated subquery, list every course whose average enrollment score is above
--the overall average score across all enrollments
SELECT c.course_name as CourseName FROM courses c WHERE (SELECT AVG(e.score) FROM enrollments e WHERE e.course_id = c.course_id)
> ( SELECT AVG(e2.score) FROM enrollments e2);

--D3 ind the employee(s) with the highest salary in their own department, using a correlated
--subquery (i.e., the employee's salary equals the max salary among employees in the same
--department)
SELECT e.first_name || ' ' || e.last_name as EmployeeName, e.salary as Salary, e.department as Department FROM employees e
WHERE e.salary = ( SELECT MAX(e2.salary) FROM employees e2  WHERE e2.department = e.department);

--D4 Using IN with a subquery, list the names of courses that have never had a single
--enrollment
SELECT course_name FROM courses WHERE course_id NOT IN (SELECT course_id FROM enrollments);

-- Section E
-- E1 Add a new column advisor_id NUMBER to the STUDENTS table, referencing
--employees(employee_id). Write the ALTER TABLE statement (do not just describe it).
ALTER TABLE students add (advisor_id number, CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id));

-- E2 Write an UPDATE statement that raises the salary of every employee in the
--"Engineering" department by 5%.
UPDATE employees SET salary = salary * 0.05 WHERE department = 'Engineering';

-- E3 Write a DELETE statement that removes all enrollments with status = 'Active' and a
--grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you
--used to confirm which rows would be affected (include both in your submission).
SELECT * FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;
delete FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;

--E4 Create a view called honor_roll that shows the full name, GPA, and enrollment date of
--every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single
--SELECT * FROM honor_roll query that would be used to check it.
CREATE VIEW honor_roll AS SELECT first_name ||' '|| last_name as fullname, gpa as gpa, enrollment_date as EnrolDate
FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
SELECT * FROM honor_roll;

-- Section F 
--F1 Using a window function (RANK() or DENSE_RANK()), rank students by GPA
--within their own enrollment cohort (group by enrollment_date, treating each distinct date as a
--cohort). Show student name, enrollment date, GPA, and rank.
SELECT first_name, last_name, gpa, enrollment_date,
RANK() OVER ( PARTITION BY enrollment_date ORDER BY GPA DESC) as gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank desc;