-- SECTION A
-- A1 Selecting students with GPA>=3.5 ORDERED IN DESCENDING GPA
select first_name, last_name, email 
from STUDENTS 
where gpa>=3.5 
ORDER BY gpa desc;


-- A2 Selecting the course name, course code and instructor
-- of all courses in Computer Science Department that has 4 credits
select course_name,course_code,instructor
from COURSES
where department='Computer Science'
and credits=4;


-- A3 Using case condition to create a report of students' name
-- for students with gpa>=3.7 (Honors)
-- for students between 3.0 and 3.69 (Good)
-- for students below 3.0 (Probation)
select first_name || ' ' || last_name as Full_name,GPA,
case
when gpa>=3.7 then 'Honors'
when gpa<=3.69 and gpa>=3.0 then 'Good'
ELSE 'Probation' 
END as STANDING
from students;


-- A4 Showing all students name and enrollment date 
-- who enrolled on or after 1-JAN-2024
-- whose email domain is email.com 
-- sorted by enrollment 
select first_name|| ' ' || last_name as Full_names,enrollment_date
from STUDENTS
where email like '%email.com'
AND enrollment_date>= DATE '2024-01-01'
ORDER BY enrollment_date asc;





-- Section B
--B1 Department name and average salary of each department 
-- rounded to 2 decimal places
--ordered by average salary in descending
select d.department_name, ROUND(AVG(e.salary),2) as average_salary
from departments d left JOIN employees e
ON d.department_name=e.department
GROUP BY d.department_name
ORDER BY average_salary DESC;


--B2 Showing every course name and the number of students enrolled in it
--counting rows in enrollments per course_id
--include courses with zero enrollments
--order by enrollment count descending
select c.course_name,
COUNT(e.student_id) as students_enrolled
FROM courses c
LEFT JOIN enrollments e 
ON c.course_id=e.course_id
GROUP BY c.course_name
order by students_enrolled DESC; 



--B3 List of courses that have more then 5 enrollments
--using Having
SELECT c.course_name,
COUNT(e.student_id) AS students_enrolled
FROM courses c
JOIN enrollments e
ON c.course_id=e.course_id
GROUP BY c.course_name 
HAVING COUNT(e.student_id)>5;


--B4 Full name and their average scores across all their enrollments
-- only including students who have at least one enrollment with a non-null score
-- average rounded to 1 deciomal place
SELECT s.first_name|| ' '||s.last_name as full_name, 
ROUND(AVG(e.score),1) AS average_score
from students s
JOIN enrollments e
ON s.student_id=e.student_id
GROUP BY s.first_name,s.last_name 
HAVING COUNT(E.SCORE)>0;


--B5 Highest, Lowest and Average GPA across all students 
SELECT MAX(gpa) as highest_gpa,
MIN(gpa) as lowest_gpa,
ROUND(AVG(gpa),1) as average_gpa
from students;



--Section C
--C1 List of enrollment as student full name course name and grade
--Using inner join
SELECT s.first_name||' '||s.last_name as full_name,
c.course_name, e.grade
from students s 
INNER JOIN enrollments e 
ON s.student_id=e.student_id 
INNER JOIN courses c 
ON e.course_id=c.course_id;


--C2 List of course with department budget
--match on courses, deprtment to departments.department_name)
--including courses with no matching department budget
SELECT c.course_name,
d.budget
FROM courses c 
LEFT JOIN departments d 
ON c.department=d.department_name;


--C3 List of every employees' name next to their managers name
--using self join
--show 'no manager' instead of null
select e.first_name|| ' '|| e.last_name as employee_name,
NVL2(m.employee_id, m.first_name || ' ' || m.last_name,'No Manager') AS manager_name
FROM employees e 
LEFT JOIN employees m
ON e.manager_id=m.employee_id;


--C4 List of all students who have no enrollments at all
select s.first_name|| ' '|| s.last_name AS full_name
FROM students s 
LEFT JOIN enrollments e 
ON s.student_id=e.student_id 
WHERE e.enrollment_id is NULL;

--C5 List of every department with the name of its manager
-- and the number of employees in that department
SELECT d.department_name,
m.first_name|| ' '||m.last_name as Manager_name,
COUNT(e.employee_id) AS employees_number
FROM departments d 
LEFT JOIN employees m 
ON d.manager_id=m.employee_id
LEFT JOIN employees e 
ON d.department_name=e.department
GROUP BY d.department_name,
m.first_name,
m.last_name;



--SECTION D
--D1 List of names of students enrolled in PL/SQL programming course code CS202 
-- using a subquery
Select first_name || ' ' || last_name AS full_name
FROM students 
where student_id IN(
    select student_id 
    FROM enrollments 
    WHERE course_id=(
        SELECT course_id 
        FROM courses 
        WHERE course_code='CS202'
    )
);




--D2 Every course whose average enrollment score is above the overall average score across all enrollments
-- Using a correlated subquery
SELECT c.course_name 
FROM courses c 
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id 
)>(
    SELECT AVG(score)
    FROM enrollments
);





--D3 Employees with the highest salary in their own department
--using correlated subquery
--Employee's salary equals the max salary among employees in the same department
SELECT e.first_name || ' ' || e.last_name AS employee_name,
e.salary,
e.department 
FROM employees e 
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);




--D4 List of the names of coyrses that have never had a single enrollment
--using IN with a subquery
SELECT course_name
FROM courses 
WHERE course_id NOT IN(
    SELECT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);





--Section E
--E1 Adding a new column advisor_id
--to students referncing employees employee_id
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);


--E2 Increase Engineering salaries by 5%
UPDATE EMPLOYEES 
SET salary=salary*1.05
WHERE department='Engineering';

--E3 Confirm rows and remove enrollments with 
--status='ACTIVE' and a grade of C and a score below 73
SELECT *
FROM enrollments 
WHERE status ='Active'
AND grade='C'
AND score<73;

DELETE FROM enrollments 
WHERE status ='Active'
AND grade='C'
AND score< 73;


--E4 Creating a view honor_roll that shows full name, GPA and enrollment date
--of every student with a GPA of 3.7 or above, ordered by GPA descending
CREATE VIEW honor_roll as
SELECT first_name|| ' ' || last_name AS full_name,
gpa,
enrollment_date
FROM students 
WHERE gpa>=3.7
ORDER BY gpa DESC;

Select * from honor_roll;




--F1 Ranking students by GPA within their enrollment 
--using a window function
SELECT 
    first_name || ' ' || last_name AS full_name,
    enrollment_date,
    gpa,
    DENSE_RANK() OVER (
        PARTITION BY enrollment_date 
        ORDER BY gpa DESC
    ) AS gpa_rank
FROM students;




