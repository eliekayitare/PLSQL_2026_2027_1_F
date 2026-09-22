-- A1: List students whose GPA is 3.5 or higher,
-- ordered from highest GPA to lowest GPA.

SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: List Computer Science courses carrying 4 credits.

SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

 -- A3: Use CASE to classify each student according to GPA.

SELECT first_name || ' ' || last_name AS student_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;  

-- A4: Find students with email.com addresses
-- who enrolled on or after 1-JAN-2024.

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1: Calculate the average employee salary for each department.

SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

-- B2: Count enrollments for every course,
-- including courses with zero enrollments.

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: Show only courses having more than 5 enrollments.

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;

-- B4: Calculate each student's average non-NULL enrollment score.

SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5: Find the highest, lowest and average GPA.

SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1: Display every enrollment with student name,
-- course name and grade.

SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s
     ON e.student_id = s.student_id
JOIN courses c
     ON e.course_id = c.course_id;

-- C2: Display every course and its department budget.

SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
       ON c.department = d.department_name;

-- C3: Display every employee and their manager.
-- Employees without managers should display 'No Manager'.

SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
       ON e.manager_id = m.employee_id;

-- C4: Find students who have no enrollments.

SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
       ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: Display each department, its manager and
-- the number of employees in that department.

SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
       ON d.manager_id = m.employee_id
LEFT JOIN employees e
       ON d.department_name = e.department
GROUP BY d.department_id,
         d.department_name,
         m.first_name,
         m.last_name;

-- D1: Find students enrolled in PL/SQL Programming.

SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id = (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
);

-- D2: Find courses whose average enrollment score
-- is higher than the overall average enrollment score.

SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e1.score)
    FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);

-- D3: Find employees earning the highest salary
-- within their own department.

SELECT first_name || ' ' || last_name AS employee_name,
       department,
       salary
FROM employees e
WHERE salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);

-- D4: Find courses that have never had an enrollment.

SELECT course_name
FROM courses
WHERE course_id IN (
    SELECT course_id
    FROM courses
    MINUS
    SELECT course_id
    FROM enrollments
);

-- E1: Add advisor_id to STUDENTS and create a foreign key linking it to EMPLOYEES(employee_id)
SELECT constraint_name
FROM user_constraints
WHERE table_name = 'STUDENTS'
AND constraint_type = 'R';


-- E2: Increase salaries of Engineering employees by 5%

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

COMMIT;

-- E3: Check which rows will be deleted. Delete active C-grade enrollments with scores below 73.

SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E4: Create a view containing students with GPA 3.7 or above. Check the honor_roll view.

CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

SELECT *
FROM honor_roll;

-- F1: Rank students by GPA within each enrollment-date cohort.

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
