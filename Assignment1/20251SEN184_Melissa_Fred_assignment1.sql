-- A1 first name, last name and email for students with gpa>=3.5 from the highest to the lowest
SELECT first_name, last_name, email FROM students 
WHERE gpa >= 3.5 
ORDER BY gpa DESC;

-- A2 all courses in computer science department that have 4 credits with their names, code and their respective instructor
SELECT course_name, course_code, instructor FROM courses 
WHERE department = 'Computer Science' AND credits = 4;

-- A3 student names and their statuses
SELECT first_name || ' ' || last_name AS student_name,
CASE WHEN gpa >= 3.7 THEN 'Honors' WHEN gpa >= 3.0 THEN 'Good' ELSE 'Probation' END AS standing
FROM students;

-- A4 students whose email domain is email.com and enrolled on or after 1 Jan 2024 showing name and enrollment date sorted by enrollment date  
SELECT first_name || ' ' || last_name AS student_name, enrollment_date
FROM students
WHERE LOWER(email) LIKE '%@email.com' AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1 show all departments name and their average salary of their employees rounded to 2 decimal places, order by average salary descending 
SELECT department AS department_name, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- B2 course name and the number of students enrolled in it, including courses with zero enrollments order by enrollment count desc
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3 List all courses that have more than 5 enrollments by the use of Having 
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;

-- B4 all students who have at least one enrollment with a non-NULL score with their full names and their average score across all enrollments  
SELECT s.first_name || ' ' || s.last_name AS full_name, ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5 highest, lowest and average gpa across all students in a single query
SELECT MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa, ROUND(AVG(gpa), 2) AS average_gpa FROM students;

-- C1 all enrollments as student full name, course name and grade and do an inner join for all the 3 tables 
SELECT s.first_name || ' ' || s.last_name AS student_name, c.course_name, e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;

-- C2 left join from courses to departments on the department name, so courses are listed even when no department budget matches 
SELECT c.course_name, c.department, d.budget AS department_budget
FROM courses c
LEFT JOIN departments d ON d.department_name = c.department;

-- C3 self join employees joined to employees again to get each manager's name NVL shows 'No manager' when the manager is null
SELECT e.first_name || ' ' || e.last_name AS employee_name,
NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

-- C4 Left join students to enrollments and keep rows where the enrollment side is null 
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.enrollment_id IS NULL;

-- C5 Joins departments to the manager and to employees by department name, then counts employees per department 
SELECT d.department_name, m.first_name || ' ' || m.last_name AS manager_name, COUNT(emp.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees emp ON emp.department = d.department_name
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;

-- D1 a subquery where you first find the course id  then the student ids enrolled in it then the student names 
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (SELECT student_id FROM enrollments WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202'));

-- D2 correlated subquery for each course, its own average score is compared with the overall average score of all enrollments 
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score) FROM enrollments e WHERE e.course_id = c.course_id) > (SELECT AVG(score) FROM enrollments);

-- D3 correlated subquery for each employee, the max salary of their own department is calculated and only employees earning that are kept 
SELECT e.first_name || ' ' || e.last_name AS employee_name, e.department, e.salary
FROM employees e
WHERE e.salary = (SELECT MAX(x.salary) FROM employees x WHERE x.department = e.department);

-- D4 Uses NOT IN with a subquery to find courses whose course_id never appears in enrollments
SELECT course_name FROM courses WHERE course_id NOT IN (SELECT course_id FROM enrollments WHERE course_id IS NOT NULL);

-- E1 Adds advisor_id to students with a foreign key to employees(employee_id)
ALTER TABLE students ADD (advisor_id NUMBER, CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id) REFERENCES employees (employee_id));

-- E2 Raises the salary of every engineering employee by 5% 
UPDATE employees SET salary = salary * 1.05 WHERE department = 'Engineering';

-- E3 (select) Preview of the rows the delete would remove: active status, grade c and score below 73
SELECT * FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E3 (delete) deletes exactly the rows matched by the select above
DELETE FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E4 (create view) creates the view honor_roll with full name, gpa and enrollment date for students with gpa 3.7 or above order by gpa desc 
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4 check view
SELECT * FROM honor_roll;

-- F1 where i ranked students by gpa inside their own enrillment date group
SELECT first_name || ' ' || last_name AS student_name, enrollment_date, gpa,
DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students;