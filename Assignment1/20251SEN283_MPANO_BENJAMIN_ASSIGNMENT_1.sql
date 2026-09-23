-- A1
SELECT first_name, last_name, email FROM students WHERE gpa>=3.5 ORDER BY gpa DESC;

--A2

SELECT course_name, course_code, instructor FROM courses WHERE department='Computer Science' AND credits=4;

-- A3

SELECT first_name, last_name,
CASE
WHEN GPA >= 3.7 THEN 'HONORS'
WHEN GPA >= 3.0 AND GPA <= 3.9 THEN 'GOOD'
WHEN GPA <= 3.0 THEN 'PROBATION'
ELSE 'INVALID'
END AS GPA_CATEGORY
FROM STUDENTS;

-- A4

SELECT first_name, last_name, enrollment_date, email FROM students WHERE email LIKE '%email.com' AND enrollment_date >= DATE '2024-01-01';

-- B1

SELECT ROUND(AVG(salary),2) AS average_salary, department FROM employees GROUP BY department ORDER BY AVG(salary) DESC;

-- B2
SELECT c.course_name as course, COUNT(e.course_id) as enrollment_count FROM courses c LEFT JOIN enrollments e ON c.course_id=e.course_id GROUP BY c.course_id, c.course_name ORDER BY enrollment_count DESC;

-- B3

SELECT c.course_name as course, COUNT(e.course_id) as enrollment_count FROM courses c LEFT JOIN enrollments e ON c.course_id=e.course_id GROUP BY c.course_id, c.course_name HAVING COUNT(e.course_id)>5;

--B4
SELECT s.first_name || ' ' || s.last_name as FULLNAMES, ROUND(AVG(e.score),1) as average_score FROM students s JOIN enrollments e ON s.student_id=e.student_id  GROUP BY s.student_id, s.first_name, s.last_name HAVING AVG(e.score) IS NOT NULL ORDER BY average_score DESC;

-- B5

SELECT MAX(GPA) as aximum_average, MIN(GPA) as minimum_average FROM students;

-- C1

SELECT s.first_name || ' ' || s.last_name AS STUDENT_NAMES, c.course_name AS COURSE, e.grade AS GRADE
FROM students s 
JOIN enrollments e ON s.student_id=e.student_id
JOIN courses c ON c.course_id=e.course_id;

-- C2

SELECT c.course_name AS course, d.budget as department_budget 
FROM courses c
INNER JOIN departments d ON c.department=d.department_name;

-- C3

SELECT e.first_name || ' ' || e.last_name AS employee_name,
CASE 
WHEN m.employee_id IS NULL THEN 'No manager'
ELSE m.first_name || ' ' || m.last_name
END AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- C4
SELECT s.first_name || ' ' || s.last_name AS STUDENT_NAME
FROM  students s
JOIN enrollments e ON e.student_id=s.student_id
WHERE e.student_id IS NULL;

-- C5

SELECT d.department_name AS department, e.first_name AS manager, COUNT(emp.employee_id) AS total_employees
FROM departments d
JOIN employees e ON d.manager_id = e.employee_id
JOIN employees emp ON d.department_name = emp.department
GROUP BY d.department_name, e.first_name;


-- D1

SELECT first_name, last_name 
FROM students 
WHERE student_id IN (SELECT student_id FROM enrollments WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202'));

-- D2

SELECT c.course_id, c.course_name 
FROM courses c WHERE (
SELECT AVG(e.score) 
FROM enrollments e
WHERE e.course_id = c.course_id
) > (
SELECT AVG(score) 
FROM enrollments);

-- D3

SELECT e1.employee_id, e1.first_name, e1.salary
FROM employees e1
WHERE e1.salary = (SELECT MAX(salary) FROM employees e2 WHERE e2.department = e1.department);

-- D4

SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
    );
    

-- E1

ALTER TABLE students
ADD advisor_id NUMBER
CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);

-- Results:
-- Table STUDENTS altered.

-- E2

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- Results:
-- Table 6 rows updated.

-- E3
SELECT * FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C' AND score < 73;

-- Results:
-- 5 rows deleted.


--E4

CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa > 3.7
ORDER BY gpa DESC;

-- Result:
-- View HONOR_ROLL created.

SELECT * FROM honor_roll;






    






