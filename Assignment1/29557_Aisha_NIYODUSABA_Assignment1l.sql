-- A1: Show students with GPA 3.5 or higher.
select first_name, last_name,email from students where  GPA >= 3.5
ORDER BY GPA DESC; 

-- A2: Show 4-credit Computer Science courses.
SELECT course_name, course_code,instructor
FROM courses
WHERE department = 'Computer Science'
AND  credits = 4;

-- A3: Classify students based on their GPA.
select first_name, last_name,
CASE 
WHEN GPA >= 3.7 THEN 'Honors'
 WHEN  GPA between 3.0 and 3.69 THEN 'Good'
 ELSE 'Probation'
 END AS standing
FROM Students;

-- A4: Show students with email.com addresses enrolled from 2024.
select first_name, last_name, enrollment_date
from students
where email like '%@email.com'
and enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


-- B1: Find the average salary for each department.
select department, 
ROUND(AVG(Salary),2) AS average_salary
from  employees
GROUP BY department 
ORDER BY AVG(salary) DESC;

-- B2: Count enrollments for each course, including courses with none.
select c.course_name, COUNT(e.course_id)
FROM courses c
LEFT JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY COUNT(E.course_id) DESC;

-- B3: Show courses with more than 5 enrollments.
SELECT c.course_name, COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.course_id) > 5;

-- B4: Find each student's average enrollment score.
SELECT s.first_name, s.last_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name, s.last_name;

-- B5: Find the highest, lowest, and average GPA.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       AVG(gpa) AS average_gpa
FROM students;

-- C1: Show each student, their course, and grade.
SELECT s.first_name || ' ' || s.last_name AS student_full_name,
       c.course_name,
       e.grade
FROM students s
JOIN enrollments e
ON s.student_id = e.student_id
JOIN courses c
ON e.course_id = c.course_id;
    
 -- C2: Show each course and its department budget.   
SELECT c.course_name,d.budget
FROM courses c
LEFT JOIN departments d
ON c.department = d.department_name;

-- C3: Show each employee and their manager.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
NVL(m.first_name, 'No Manager') ||
 CASE
    WHEN m.first_name IS NOT NULL THEN ' ' || m.last_name
        ELSE ''
       END AS manager_name
FROM employees e
LEFT JOIN employees m
    ON e.manager_id = m.employee_id;
    
-- C4: Show students who have no enrollments.    
SELECT s.first_name,
       s.last_name
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: Show each department, manager and number of employees 
SELECT d.department_name, m.first_name || ' ' || m.last_name 
AS manager_name, 
COUNT(e.employee_id) AS employee_count 
FROM departments d 
JOIN employees m ON d.manager_id = m.employee_id 
JOIN employees e ON e.department = d.department_name 
GROUP BY d.department_name, m.first_name, m.last_name;

-- D1: Find students who are enrolled in PL/SQL Programming
SELECT first_name, last_name
FROM students
WHERE student_id IN
(SELECT student_id
FROM enrollments
WHERE course_id =
 (SELECT course_id
 FROM courses
 WHERE course_code = 'CS202' )
);

-- D2: use of correlated subquery
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id) > (SELECT AVG(score) FROM enrollments
);

-- D3: Find employees with the highest salary in their own department.
SELECT e.first_name,
       e.last_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department);

-- E1: Add an advisor_id column to STUDENTS and make it a foreign key referencing EMPLOYEES.
ALTER TABLE students
ADD (
    advisor_id NUMBER,
    CONSTRAINT fk_students_advisor
        FOREIGN KEY (advisor_id)
        REFERENCES employees(employee_id));
        
-- E2: Increase the salary of Engineering employees by 5%.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3: Firstly weCheck the enrollments that meet the deletion conditions.
SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;
-- and then Delete active enrollments with grade C and score below 73.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  
 -- E4: Create a view for students with a GPA of 3.7 or higher.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7;
-- Display the honor roll from highest GPA to lowest.
SELECT *
FROM honor_roll
ORDER BY gpa DESC;

-- F1: Rank students by GPA within each enrollment-date cohort.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students;

---------------------------------------------------------------------