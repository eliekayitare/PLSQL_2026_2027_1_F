-- INSY 8311 Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Lorie Altessa UGANJE - 28820

----------------------------SECTION A------------------------------------------------------------------------------
-----------A1---------------------------
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-----------A2---------------------------
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;
-----------A3---------------------------
SELECT first_name, last_name,
  CASE
    WHEN gpa >= 3.7 THEN 'Honors'
    WHEN gpa >= 3.0 THEN 'Good'
    ELSE 'Probation'
  END AS standing
FROM students;
-----------A4---------------------------
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
--------------------------------------SECTION B-------------------------------------------------------------
-----------B1---------------------------
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;
------------B2--------------------------
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
-----------B3----------------------------
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

----------B4------------------------------
SELECT s.first_name || ' ' || s.last_name AS full_name,
  ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;

---------B5-------------------------------
SELECT MAX(gpa) AS highest_gpa,
  MIN(gpa) AS lowest_gpa,
  ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
--------------------------------------SECTION C-------------------------------------------------------------
-----------C1---------------------------
SELECT s.first_name || ' ' || s.last_name AS full_name,
  c.course_name,
  e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;

-----------C2---------------------------
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON d.department_name = c.department;

-----------C3---------------------------
SELECT e.first_name || ' ' || e.last_name AS employee_name,
  COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

-----------C4---------------------------
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.enrollment_id IS NULL;

-----------C5---------------------------
SELECT d.department_name,
  COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
  COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.manager_id, m.first_name, m.last_name
ORDER BY d.department_name;
--------------------------------------SECTION D-------------------------------------------------------------
-----------D1---------------------------
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
WHERE s.student_id IN (
  SELECT e.student_id
  FROM enrollments e
  JOIN courses c ON c.course_id = e.course_id
  WHERE c.course_code = 'CS202'
);

-----------D2---------------------------
SELECT c.course_name
FROM courses c
WHERE (
  SELECT AVG(e.score)
  FROM enrollments e
  WHERE e.course_id = c.course_id
) > (
  SELECT AVG(score) FROM enrollments
);

-----------D3---------------------------
SELECT e.first_name || ' ' || e.last_name AS employee_name,
  e.department,
  e.salary
FROM employees e
WHERE e.salary = (
  SELECT MAX(e2.salary)
  FROM employees e2
  WHERE e2.department = e.department
);

-----------D4---------------------------
SELECT c.course_name
FROM courses c
WHERE c.course_id NOT IN (
  SELECT e.course_id
  FROM enrollments e
  WHERE e.course_id IS NOT NULL
);
--------------------------------------SECTION E-------------------------------------------------------------
-----------E1---------------------------
ALTER TABLE students
ADD (
  advisor_id NUMBER,
  CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id)
    REFERENCES employees (employee_id)
);

-----------E2---------------------------
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-----------E3---------------------------
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-----------E4---------------------------
CREATE OR REPLACE VIEW honor_roll AS
SELECT s.first_name || ' ' || s.last_name AS full_name,
  s.gpa,
  s.enrollment_date
FROM students s
WHERE s.gpa >= 3.7
ORDER BY s.gpa DESC;

-- Check the view.
SELECT * FROM honor_roll;

--------------------------------------SECTION F (BONUS)-----------------------------------------------------
-----------F1---------------------------
SELECT s.first_name || ' ' || s.last_name AS full_name,
  s.enrollment_date,
  s.gpa,
  RANK() OVER (PARTITION BY s.enrollment_date ORDER BY s.gpa DESC) AS gpa_rank
FROM students s
ORDER BY s.enrollment_date, gpa_rank;