-- Section A, Filtering Sorting and Expressions.

-- Query A1: Select first name, last name, and email for students with a GPA 
-- of 3.5 or higher and results are in descending order by GPA.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- Query A2: Displays course name, course code and instructor 
-- of courses carrying exactly 4 credits in the  computer science department.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;



 -- Query A3: Use a conditional CASE statement to categorize students into
--  ('Honors', 'Good', or 'Probation') based on their GPA.
-- For students with gpa that higher than 3.7, they fall into Honors category
-- for students with gpa between 3.69 and 3.0, they fall into Good category
-- for Students below 3.0 fall under Probation.
SELECT 
    first_name || ' ' || last_name AS Names,
    gpa,
    CASE 
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa <= 3.69 and gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS Standing
FROM students;



-- Query A4: Filter students registered with the 'email.com' domain who enrolled 
-- on or after January 1, 2024, using enrollment_date from the STUDENTS table.
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;





-- 
-- SECTION B: Aggregation and Grouping
-- 

-- B1: Calculate average salary per department rounded to 2 decimal places, ordered descending.
SELECT 
    d.department_name, 
    round(avg(e.salary), 2) AS Average_Salary
FROM departments d
JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name
ORDER BY Average_Salary DESC;
 

-- B2: Count total student enrollments per course including courses with zero enrollments, ordered descending.
SELECT 
    c.course_name, count(e.enrollment_id) AS Total_Enrollments
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY Total_Enrollments DESC;
 

-- B3: List courses with more than 5 enrollments using HAVING.
SELECT c.course_name, COUNT(*) AS Total_Enrollments 
FROM courses c 
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(*) > 5;


-- B4: Calculate average score rounded to 1 decimal place per student, ignoring students without non-NULL scores.
SELECT 
    s.first_name || ' ' || s.last_name AS Full_name, 
    round(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;


-- B5: Find the maximum, minimum, and average GPA across all students in a single query with column aliases.
SELECT 
    MAX(gpa) AS Highest_gpa, 
    MIN(gpa) AS Lowest_gpa, 
    AVG(gpa) AS Average_gpa
FROM students;





-- =========================================================
-- SECTION C: Joins

-- C1: List student name, course name, and grade using inner joins across 3 tables.
SELECT 
    s.first_name || ' ' || s.last_name AS Names, 
    c.course_name, 
    e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;


-- C2: List courses with department budgets using LEFT JOIN to include courses without budget matches.
SELECT 
    c.course_name, 
    d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;


-- C3: Self-join on EMPLOYEES to list employees and their managers, showing 'No Manager' if NULL.
SELECT 
    e.first_name || ' ' || e.last_name AS employee_name, 
    CASE 
        WHEN e.manager_id IS NULL THEN 'No Manager'
        ELSE m.first_name || ' ' || m.last_name 
    END AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;


-- C4: Find students with zero enrollments using a LEFT JOIN filtered for NULL enrollment IDs.
-- Currently every student has at least 1 enrollment, meaning that this query produces zero rows
SELECT 
    s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;


--C5 List of every department with the name of its manager and the number of employees in that department
SELECT 
      d.department_name,
      m.first_name|| ' '|| m.last_name as Manager_name,
      COUNT(e.employee_id) AS Number_of_Employees
FROM departments d 
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name,m.first_name,m.last_name;



-- =========================================================
-- SECTION D: Subqueries


-- D1: Students in "PL/SQL Programming" (CS202) using subqueries
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202')
);


-- D2: Courses with avg score above overall avg using correlated subquery
SELECT course_id, course_name
FROM courses c
WHERE (SELECT AVG(score) FROM enrollments WHERE course_id = c.course_id) > (SELECT AVG(score) FROM enrollments);


-- D3: Highest earning employee in each department using correlated subquery
SELECT employee_id, first_name || ' ' || last_name AS employee_name, department, salary
FROM employees e1
WHERE salary = (SELECT MAX(salary) FROM employees e2 WHERE e2.department = e1.department);


-- D4: Courses with zero enrollments using NOT IN
SELECT course_name
FROM courses
WHERE course_id NOT IN (SELECT DISTINCT course_id FROM enrollments WHERE course_id IS NOT NULL);



-- =========================================================
-- SECTION E: Data Definition & Manipulation


-- E1: Add advisor_id referencing employees
ALTER TABLE students 
ADD advisor_id NUMBER REFERENCES employees(employee_id);


-- E2: Increase Engineering salaries by 5%
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';


-- E3: SELECT verification first, then DELETE
-- Step 1: Select rows to check
SELECT * FROM enrollments 
WHERE status = 'Active' AND grade = 'C' AND score < 73;
-- Step 2: Delete rows
DELETE FROM enrollments 
WHERE status = 'Active' AND grade = 'C' AND score < 73;


-- E4: Create honor_roll view for students with GPA >= 3.7 and query it
CREATE VIEW honor_roll AS
SELECT 
    first_name || ' ' || last_name AS full_name, 
    gpa, 
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- Verification
SELECT * FROM honor_roll;




-- =========================================================
-- SECTION F: Bonus
-- =========================================================

-- F1: Rank students by GPA within their enrollment cohort using RANK().
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students;