-- INSY 8311 Assignment 1: SQL Mastery
-- Kenny Niyonshuti | 29367
-- NOTE: Replace each "EXPLAIN" line with your own explanation.

-- ===== SECTION A =====

-- A1 EXPLAIN:
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2 EXPLAIN:
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
AND credits = 4;

-- A3 EXPLAIN:
SELECT first_name || ' ' || last_name AS full_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4 EXPLAIN:
SELECT first_name || ' ' || last_name AS full_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- ===== SECTION B =====

-- B1 EXPLAIN:
SELECT department,
       ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- B2 EXPLAIN:
SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3 EXPLAIN:
SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.course_id) > 5
ORDER BY enrollment_count DESC;

-- B4 EXPLAIN:
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY full_name;

-- B5 EXPLAIN:
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- ===== SECTION C =====

-- C1 EXPLAIN:
SELECT s.first_name || ' ' || s.last_name AS full_name,
       c.course_name,
       e.grade
FROM enrollments e
INNER JOIN students s
ON e.student_id = s.student_id
INNER JOIN courses c
ON e.course_id = c.course_id;

-- C2 EXPLAIN:
SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
ON c.department = d.department_name;

-- C3 EXPLAIN:
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
           WHEN m.employee_id IS NULL
           THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM employees e
LEFT JOIN employees m
ON e.manager_id = m.employee_id;

-- C4 EXPLAIN:
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e
ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5 EXPLAIN:
SELECT d.department_name,
       CASE
           WHEN m.employee_id IS NULL
           THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
ON d.manager_id = m.employee_id
LEFT JOIN employees e
ON d.department_name = e.department
GROUP BY d.department_name, m.employee_id, m.first_name, m.last_name
ORDER BY d.department_name;

-- ===== SECTION D =====

-- D1 EXPLAIN:
SELECT first_name || ' ' || last_name AS full_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id IN (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
);

-- D2 EXPLAIN:
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);

-- D3 EXPLAIN:
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.salary,
       e.department
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);

-- D4 EXPLAIN:
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);

-- ===== SECTION E (these change data: run once) =====

-- E1 EXPLAIN:
ALTER TABLE students
ADD advisor_id NUMBER
REFERENCES employees(employee_id);

-- E2 EXPLAIN:
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3 EXPLAIN (preview SELECT first):
SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

-- E3 EXPLAIN (DELETE, same conditions):
DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

-- E4 EXPLAIN:
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4 EXPLAIN (check the view):
SELECT * FROM honor_roll;

-- ===== SECTION F (bonus) =====

-- F1 EXPLAIN:
SELECT first_name || ' ' || last_name AS full_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
