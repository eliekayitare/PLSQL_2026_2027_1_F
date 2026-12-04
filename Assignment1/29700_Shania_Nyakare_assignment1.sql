
--ASSIGNMENT 1
--SECTION A: Filtering, Sorting, and Expressions 

--A1
SELECT first_name, last_name, email FROM students
WHERE gpa >= 3.5 
ORDER BY gpa DESC;

--A2 
SELECT course_name, course_code, instructor FROM courses
WHERE department = 'Computer Science' AND credits = 4;

--A3
SELECT first_name, last_name,
case 
 when gpa >= 3.7 then
     'Honors'
 when gpa >= 3.0 AND gpa < 3.69 then
     'Good '
 when gpa < 3.0 then
     'Probation'
END AS Standing
FROM students;

--A4
SELECT first_name || '  ' || last_name AS Names, enrollment_date FROM students
WHERE email LIKE '%@email.com' AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


--SECTION B: Aggregation and Grouping 


--B1
SELECT d.department_name, round(avg(e.salary), 2) AS average_salary FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY average_salary desc; 

--B2
SELECT c.course_name, count(e.student_id) AS enrollment_count FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count desc;

--B3
SELECT c.course_name, COUNT(e.student_id) AS enrollment_count
FROM courses c
JOIN enrollments e
ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.student_id) > 5;

--B4
SELECT s.first_name || ' ' || s.last_name AS "FULL NAMES", ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;


-- B5
SELECT MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa, AVG(gpa) AS average_gpa FROM students;


-- SECTION C: JOINS

-- C1
SELECT s.first_name || ' ' || s.last_name AS student_full_name, c.course_name, e.grade FROM enrollments e
INNER JOIN students s ON e.student_id = s.student_id
INNER JOIN courses c ON e.course_id = c.course_id;


-- C2
SELECT c.course_name, d.budget FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;


-- C3
SELECT e.first_name || '  ' || e.last_name AS employee_name,
CASE
 WHEN e.manager_id IS NULL THEN 
    'No Manager'
 ELSE 
    m.first_name || '  ' || m.last_name
END AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- C4
SELECT s.first_name, s.last_name FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;


-- C5
SELECT d.department_name,
     e.first_name || '  ' || e.last_name AS manager_name,
     COUNT(emp.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees e ON d.manager_id = e.employee_id
LEFT JOIN employees emp ON emp.department = d.department_name
GROUP BY d.department_name,  e.first_name, e.last_name;


-- SECTION D: SUBQUERIES

-- D1
SELECT first_name, last_name FROM students
WHERE student_id IN (
    SELECT student_id FROM enrollments
    WHERE course_id IN (
        SELECT course_id FROM courses
        WHERE course_code = 'CS202'
    )
);


-- D2
SELECT c.course_name FROM courses c
WHERE (
    SELECT AVG(e1.score) FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);


-- D3
SELECT first_name, last_name, salary, department FROM employees e
WHERE salary = (
    SELECT MAX(e2.salary) FROM employees e2 WHERE e2.department = e.department
);


-- D4
SELECT course_name FROM courses
WHERE course_id IN (
    SELECT course_id FROM courses MINUS SELECT course_id FROM enrollments
);


-- SECTION E: DATA DEFINITION AND MANIPULATION

-- E1
ALTER TABLE students
ADD (advisor_id NUMBER REFERENCES employees(employee_id));

-- E2
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3
-- Check and delete active C-grade enrollments with scores below 73
SELECT * FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;

DELETE FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;


-- E4
-- Create and check the honor_roll view for students with GPA 3.7 or above
CREATE VIEW honor_roll 
AS SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date FROM students 
WHERE gpa >= 3.7 
ORDER BY gpa DESC;

SELECT *FROM honor_roll;



-- SECTION F:BONUS

-- F1
SELECT first_name || ' ' || last_name AS student_name,
enrollment_date,
gpa,
RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students;