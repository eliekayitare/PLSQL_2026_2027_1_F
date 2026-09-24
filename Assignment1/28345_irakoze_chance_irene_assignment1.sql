--------------------------------------------------------------------------------
-- AUCA DATABASE DEVELOPMENT WITH PL/SQL - ASSIGNMENT 1
-- Student Name: Irakoze Chance Irene
-- Student ID: 28345
-- Branch: 28345_irakoze_chance_irene_assignment1
--------------------------------------------------------------------------------

-- =============================================================================
-- SECTION A: FILTERING, SORTING, AND EXPRESSIONS (15 pts)
-- =============================================================================

-- A1 (3 pts): List first name, last name, and email of students with GPA >= 3.5, ordered high to low.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2 (3 pts): List all 4-credit courses in the "Computer Science" department.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

-- A3 (4 pts): Categorize student GPA into standing levels using a CASE expression.
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE 
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa BETWEEN 3.0 AND 3.69 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4 (5 pts): List students with email domain email.com enrolled on or after 1-JAN-2024.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com' 
  AND enrollment_date >= TO_DATE('2024-01-01', 'YYYY-MM-DD')
ORDER BY enrollment_date ASC;


-- =============================================================================
-- SECTION B: AGGREGATION AND GROUPING (20 pts)
-- =============================================================================

-- B1 (4 pts): Show average salary per department rounded to 2 decimal places, ordered descending.
SELECT department_name,
       ROUND(AVG(salary), 2) AS avg_salary
FROM departments d
JOIN employees e ON d.department_name = e.department
GROUP BY department_name
ORDER BY avg_salary DESC;

-- B2 (4 pts): Count total enrollments per course including courses with zero enrollments.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3 (4 pts): List courses with strictly more than 5 enrollments using HAVING.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;

-- B4 (4 pts): Show full name and average score across non-null enrollments per student.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5 (4 pts): Calculate maximum, minimum, and average GPA across all students in one query.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


-- =============================================================================
-- SECTION C: JOINS (25 pts)
-- =============================================================================

-- C1 (5 pts): Inner join listing student full name, course name, and grade.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;

-- C2 (5 pts): Outer join courses with department budget, including courses without budget matches.
SELECT c.course_name,
       c.department,
       d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- C3 (5 pts): Self-join on EMPLOYEES to list employees and their managers ('No Manager' if NULL).
SELECT emp.first_name || ' ' || emp.last_name AS employee_name,
       NVL(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name
FROM employees emp
LEFT JOIN employees mgr ON emp.manager_id = mgr.employee_id;

-- C4 (5 pts): Outer join to identify students with no course enrollments.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       s.email
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

-- C5 (5 pts): Join departments with department managers and count total employees per department.
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;


-- =============================================================================
-- SECTION D: SUBQUERIES (20 pts)
-- =============================================================================

-- D1 (5 pts): Subquery finding students enrolled in CS202 ("PL/SQL Programming").
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202')
);

-- D2 (5 pts): Correlated subquery listing courses with average score above global average score.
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

-- D3 (5 pts): Correlated subquery finding the highest paid employee(s) per department.
SELECT first_name || ' ' || last_name AS employee_name,
       department,
       salary
FROM employees e1
WHERE salary = (
    SELECT MAX(salary)
    FROM employees e2
    WHERE e2.department = e1.department
);

-- D4 (5 pts): Subquery using IN to list courses that have never had an enrollment.
SELECT course_name, course_code
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);


-- =============================================================================
-- SECTION E: DATA DEFINITION & MANIPULATION (15 pts)
-- =============================================================================

-- E1 (4 pts): Alter STUDENTS table to add foreign key reference to EMPLOYEES.
ALTER TABLE students ADD advisor_id NUMBER CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);

-- E2 (4 pts): Update statement increasing salary of Engineering employees by 5%.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3 (3 pts): Select to verify, followed by Delete statement removing specific Active 'C' enrollments.
-- Verification Query:
SELECT *
FROM enrollments
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;

-- Execution Delete Query:
DELETE FROM enrollments
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;

-- E4 (4 pts): Create honor_roll view for students with GPA >= 3.7 and verify output.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- Verification Query for View:
SELECT * FROM honor_roll;


-- =============================================================================
-- SECTION F: BONUS (5 pts Extra Credit)
-- =============================================================================

-- F1 (5 pts): Window function ranking students by GPA within their enrollment date cohort.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;