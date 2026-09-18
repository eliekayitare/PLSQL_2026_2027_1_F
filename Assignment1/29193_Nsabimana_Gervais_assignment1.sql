-- INSY 8311 - Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Student: Nsabimana Gervais (29193)
-- Database: Oracle XE on XEPDB1, connected as the lecturer user

-- SECTION A: Filtering, Sorting, and Expressions

-- A1: Students with GPA >= 3.5; WHERE filters, then order GPA from highest.
SELECT first_name,
    last_name,
    email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: Only 4-credit courses from the Computer Science department.
SELECT course_name,
    course_code,
    instructor
FROM courses
WHERE department = 'Computer Science'
    AND credits = 4;

-- A3: CASE assigns a standing label to each student based on their GPA.
SELECT first_name,
    last_name,
    gpa,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;

-- A4: Students with an email.com domain enrolled on or after 1 Jan 2024.
SELECT first_name,
    last_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
    AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- SECTION B: Aggregation and Grouping

-- B1: Average salary per department, rounded to 2 decimals, highest first.
SELECT department,
    ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

-- B2: Enrolled student count per course; LEFT JOIN keeps courses with 0 enrolled.
SELECT c.course_name,
    COUNT(e.enrollment_id) AS student_count
FROM courses c
    LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY student_count DESC;

-- B3: HAVING keeps only courses that have more than 5 enrollments.
SELECT c.course_name,
    COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
    JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

-- B4: Average score per student; WHERE drops NULL scores before grouping.
SELECT s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS average_score
FROM students s
    JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name,
    s.last_name
ORDER BY average_score DESC;

-- B5: Highest, lowest and average GPA in one query, each in its own column.
SELECT MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- SECTION C: Joins

-- C1: Each enrollment with student name, course name and grade (inner joins).
SELECT s.first_name || ' ' || s.last_name AS student_name,
    c.course_name,
    e.grade
FROM students s
    INNER JOIN enrollments e ON s.student_id = e.student_id
    INNER JOIN courses c ON e.course_id = c.course_id;

-- C2: Every course with its department budget; LEFT JOIN keeps all courses.
SELECT c.course_name,
    c.department,
    d.budget AS department_budget
FROM courses c
    LEFT JOIN departments d ON c.department = d.department_name;

-- C3: Self-join on employees; NVL shows 'No Manager' when manager_id is NULL.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
    LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- C4: Students with no enrollments, found via the NULL side of the LEFT JOIN.
SELECT s.first_name,
    s.last_name,
    s.email
FROM students s
    LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

-- C5: Each department with its manager's name and its number of employees.
SELECT d.department_name,
    e.first_name || ' ' || e.last_name AS manager_name,
    COUNT(emp.employee_id) AS employee_count
FROM departments d
    LEFT JOIN employees e ON d.manager_id = e.employee_id
    LEFT JOIN employees emp ON d.department_name = emp.department
GROUP BY d.department_name,
    e.first_name,
    e.last_name
ORDER BY d.department_name;

-- SECTION D: Subqueries

-- D1: Students enrolled in CS202, found with nested subqueries instead of a join.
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

-- D2: Courses whose average score is above the overall average.
-- The subquery is correlated because it references c.course_id.
SELECT c.course_name,
    ROUND(AVG(e.score), 1) AS course_average_score
FROM courses c
    JOIN enrollments e ON c.course_id = e.course_id
WHERE (
        SELECT AVG(e2.score)
        FROM enrollments e2
        WHERE e2.course_id = c.course_id
    ) > (
        SELECT AVG(e3.score)
        FROM enrollments e3
    )
GROUP BY c.course_name
ORDER BY course_average_score DESC;

-- D3: Employees earning the highest salary within their own department.
-- Correlated subquery compares each salary to the department maximum.
SELECT first_name,
    last_name,
    department,
    salary
FROM employees e
WHERE salary = (
        SELECT MAX(e2.salary)
        FROM employees e2
        WHERE e2.department = e.department
    )
ORDER BY department;

-- D4: Courses that have never been enrolled, using NOT IN with a subquery.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
        SELECT course_id
        FROM enrollments
    );

-- SECTION E: Data Definition & Manipulation

-- E1: Add advisor_id to students and link it to employees(employee_id).
ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id) REFERENCES employees(employee_id);

-- E2: 5% salary increase for every employee in Engineering.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3: SELECT first to confirm the rows that the DELETE will remove.
SELECT enrollment_id,
    student_id,
    course_id,
    enrollment_date,
    grade,
    score,
    status
FROM enrollments
WHERE status = 'Active'
    AND grade = 'C'
    AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
    AND grade = 'C'
    AND score < 73;

-- E4: Honor roll view of students with GPA >= 3.7, then check it.
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

SELECT *
FROM honor_roll;

-- SECTION F: Bonus

-- F1: RANK orders students by GPA inside each enrollment-date cohort.
SELECT first_name,
    last_name,
    enrollment_date,
    gpa,
    RANK() OVER (
        PARTITION BY enrollment_date
        ORDER BY gpa DESC
    ) AS gpa_rank
FROM students
ORDER BY enrollment_date,
    gpa_rank;