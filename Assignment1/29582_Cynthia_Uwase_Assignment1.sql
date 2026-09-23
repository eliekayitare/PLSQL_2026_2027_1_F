-- A1: List students with a GPA of 3.5 or higher,
-- showing their first name, last name, and email,
-- ordered from highest GPA to lowest GPA.

SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: List Computer Science courses that carry 4 credits.
-- Display the course name, course code, and instructor.

SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

  -- A3: Classify every student based on GPA using CASE.
-- GPA 3.7 or higher = Honors, 3.0 to 3.69 = Good,
-- and below 3.0 = Probation.

SELECT first_name,
       last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4: List students whose email domain is email.com
-- and whose enrollment date is on or after 1-JAN-2024.
-- Use enrollment_date from the STUDENTS table.

SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1: Calculate the average salary of employees in each department.
-- Round the average salary to 2 decimal places and order
-- departments from the highest average salary to the lowest.

SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

-- B2: Count the number of students enrolled in each course.
-- Use a LEFT JOIN so courses with zero enrollments are also included.
-- Order the courses from the highest enrollment count to the lowest.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: List courses that have more than 5 enrollments.
-- GROUP BY counts enrollments for each course,
-- and HAVING filters the grouped results.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.course_id) > 5;

-- B4: Calculate the average score for each student.
-- Only include students who have at least one non-NULL score.
-- Round the average score to 1 decimal place.

SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5: Find the highest, lowest, and average GPA
-- across all students in a single query.

SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1: List every enrollment with the student's full name,
-- the course name, and the grade.
-- Use an INNER JOIN across STUDENTS, ENROLLMENTS, and COURSES.

SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
        ON s.student_id = e.student_id
INNER JOIN courses c
        ON e.course_id = c.course_id;

        -- C2: List every course together with the budget of its department.
-- Use a LEFT JOIN so courses without a matching department
-- are still included in the results.

SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
       ON c.department = d.department_name;

 -- C3: List every employee together with their manager.
-- Use a self-join on the EMPLOYEES table.
-- Employees without a manager should display 'No Manager'.

SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
       ON e.manager_id = m.employee_id;

  -- C4: List students who have no enrollments.
-- Use a LEFT JOIN and filter for students where
-- no matching enrollment exists.

SELECT s.first_name,
       s.last_name
FROM students s
LEFT JOIN enrollments e
       ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: List every department with its manager's name
-- and the number of employees in that department.
-- Join DEPARTMENTS.manager_id to EMPLOYEES.employee_id
-- and count employees based on the department name.

SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
       ON d.manager_id = m.employee_id
LEFT JOIN employees e
       ON d.department_name = e.department
GROUP BY d.department_name,
         m.first_name,
         m.last_name;

-- D1: List the names of students enrolled in PL/SQL Programming.
-- Use a subquery to find the course_id for course code CS202,
-- then use that result to find the students enrolled in the course.

SELECT first_name,
       last_name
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

-- D2: List courses whose average enrollment score is above
-- the overall average score across all enrollments.
-- The subquery calculates the average score for each course,
-- while the inner correlated subquery calculates the overall average.

SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e1.score)
    FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
);

-- D3: Find the employee(s) with the highest salary
-- in their own department using a correlated subquery.

SELECT e.first_name,
       e.last_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);

-- D4: List courses that have never had an enrollment.
-- Use IN with a subquery to find course IDs that appear
-- in the ENROLLMENTS table.

SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);

-- E1: Add advisor_id to the STUDENTS table.
-- The column stores the employee ID of the student's advisor
-- and references EMPLOYEES(employee_id).

ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);

-- E2: Increase the salary of every employee
-- in the Engineering department by 5%.

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3: First, identify enrollments that will be deleted.
-- The affected rows must have Active status, grade C,
-- and a score below 73.

SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

  -- E4: Create the honor_roll view.
-- The view contains students with a GPA of 3.7 or above,
-- showing their full name, GPA, and enrollment date,
-- ordered by GPA from highest to lowest.

CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- F1: Rank students by GPA within their enrollment cohort (enrollment_date)
-- Uses the RANK() window function partitioned by enrollment_date and ordered by gpa DESC.

SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    RANK() OVER (
        PARTITION BY enrollment_date 
        ORDER BY gpa DESC
    ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;