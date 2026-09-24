-- SECTION A: FILTERING, SORTING, EXPRESSIONS
-- A1: List first name, last name, and email of students with GPA >= 3.5.
-- I used WHERE to filter for GPA >= 3.5, and ORDER BY DESC to sort highest first.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-- A2: List CS department courses with 4 credits.
-- I used AND to filter on two conditions: department and credits.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;
SELECT first_name, last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa BETWEEN 3.0 AND 3.69 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4: Students with email.com domain enrolled on/after 1-JAN-2024.
-- I used LIKE '%email.com' to match the domain, and DATE literal for the comparison.
-- ORDER BY sorts by enrollment date.
SELECT first_name, last_name, enrollement_date
FROM students
WHERE email LIKE '%email.com'
  AND enrollement_date >= DATE '2024-01-01'
ORDER BY enrollement_date;
-- SECTION B: AGGREGATION & GROUPING
-- B1: Average salary per department, rounded to 2 decimals.
-- I used GROUP BY to group rows per department, and AVG() to calculate the average.
-- ORDER BY DESC sorts from highest average salary to lowest.
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;
-- B2: Count enrollments per course, including courses with zero enrollments.
-- I used a LEFT JOIN to keep all courses even if they have no matching enrollments.
-- COUNT(e.enrollment_id) counts only non-null enrollment IDs, so courses with zero show 0.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;
-- B3: Use HAVING to filter groups after aggregation.
-- HAVING works like WHERE but for aggregated results (after GROUP BY).
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5;
-- B4: Average score per student, only students with at least one non-NULL score.
-- WHERE filters out NULL scores before grouping.
-- The || operator concatenates first and last name into a full name.
-- ROUND(..., 1) rounds to 1 decimal place.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name, s.last_name;
-- B5: Multiple aggregates in one query.
-- MAX, MIN, and AVG are all calculated in a single SELECT without GROUP BY,
-- which means they aggregate over the entire table.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       AVG(gpa) AS average_gpa
FROM students;
-- SECTION C: JOINS
-- C1: List enrollment details: student full name, course name, and grade.
-- I used INNER JOIN across three tables (ENROLLMENTS, STUDENTS, COURSES).
-- The || operator concatenates first and last name into a full name.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;
-- C2: List every course with its department's budget.
-- I used a LEFT JOIN to include courses even if no matching department budget exists.
-- The join condition matches courses.department to departments.department_name.
SELECT c.course_name, d.bugdet
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;
SELECT column_name FROM user_tab_columns WHERE table_name = 'DEPARTMENTS';
-- C3: Self-join EMPLOYEES to show employee and manager names.
-- I used a LEFT JOIN on the same table (aliased as e for employee, m for manager).
-- NVL replaces NULL with 'No Manager' for employees who have no manager.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;
-- C4: List students with no enrollments at all (using JOIN, not subquery).
-- I used a LEFT JOIN and filtered for NULL on the right side.
-- Students with no matching enrollment will have NULL in e.enrollment_id.
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;
-- C5: Departments with manager name and employee count.
-- I used two joins: one to get the manager's name, and one to count employees.
-- GROUP BY ensures one row per department.
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, m.first_name, m.last_name;

-- SECTION D: SUBQUERIES
-- D1: List students enrolled in "PL/SQL Programming" (CS202) using a subquery.
-- I used an IN subquery. The innermost subquery finds the course_id for CS202.
-- The outer subquery finds students enrolled in that course_id.
-- The main query gets the names of those students.
SELECT first_name, last_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id = (
        SELECT course_id FROM courses WHERE course_code = 'CS202'));
        -- D2: Courses whose average enrollment score is above the overall average.
-- I used a correlated subquery: the inner query references c.course_id from the outer query.
-- The inner query calculates the average score for each specific course.
-- The subquery in the WHERE clause gets the overall average across ALL enrollments.
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score)
       FROM enrollments e
       WHERE e.course_id = c.course_id) > (
    SELECT AVG(score) FROM enrollments);
    -- D3: Employee(s) with the highest salary in their own department.
-- I used a correlated subquery: the inner query references e.department from the outer query.
-- The inner query finds the max salary for each department.
-- The outer query returns employees whose salary matches that max.

-- D4: Courses that have never had a single enrollment (using IN with a subquery).
-- I used NOT IN with a subquery that returns all course_ids that DO have enrollments.
-- The outer query finds courses whose course_id is NOT in that list.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id FROM enrollments);
    
    -- SECTION E: DATA DEFINITION & MANIPULATION
    -- E1: Add a new column advisor_id NUMBER to the STUDENTS table.
-- I used ALTER TABLE to modify the structure of an existing table.
-- The REFERENCES clause creates a foreign key to employees(employee_id).
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);
-- E2: Raise the salary of every employee in the Engineering department by 5%.
-- I used an UPDATE statement with a calculation on the salary column.
-- The WHERE clause limits the update to only Engineering employees.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
-- E3a: First, SELECT to confirm which rows would be affected by the DELETE.
-- This shows us the enrollments with status='Active', grade='C', and score < 73.
SELECT * FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E3b: Now, DELETE those same rows.
-- The WHERE clause matches exactly what the task asked for.
DELETE FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;
-- E4a: Create a view called honor_roll for students with GPA >= 3.7.
-- I used CREATE OR REPLACE VIEW so it can be re-run without error.
-- The || operator concatenates first and last name into a full name.
-- ORDER BY sorts the view results by GPA descending.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollement_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4b: Query the view to check it.
-- SELECT * FROM honor_roll shows all rows and columns in the view.
SELECT * FROM honor_roll;

-- SECTION F: BONUS
-- F1: Rank students by GPA within their own enrollment cohort.
-- I used the RANK() window function with PARTITION BY enrollment_date.
-- This means for each distinct enrollment date, the students are ranked by GPA (highest first).
-- Students with the same GPA on the same date will receive the same rank.
SELECT first_name || ' ' || last_name AS student_name,
       enrollement_date,
       gpa,
       RANK() OVER (PARTITION BY enrollement_date ORDER BY gpa DESC) AS rank
FROM students;



    

