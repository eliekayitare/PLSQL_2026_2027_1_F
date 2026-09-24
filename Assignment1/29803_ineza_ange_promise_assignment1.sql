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


-- Section B, Aggregation and Groupings

--QUERY B1: Department names and average salary
--round to 2 decimal places
--order by average salary descending
SELECT d.department_name,
ROUND(AVG(e.salary), 2) AS avg_salary
FROM employees e
JOIN departments d ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY avg_salary DESC;

--Query B2: Course's names and number of student enrolled in each course
--including courses with zero enrollments
-- orde course count by descending order
SELECT c.course_name,
COUNT(e.enrollment_id) AS number_of_students
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY number_of_students DESC;

--Query B3: Listing courses that has more than 5 enrollments
SELECT c.course_name,
COUNT(e.enrollment_id) AS number_of_students
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id)>5;

--Query B4: Show names and average score of each student
--INclude students who have at least one enrollment with a non-NULL score 
--Round the average to 1 decimal place. 
SELECT last_name||' '|| first_name AS students_name,
ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

--Query B5: Find the highest, lowest, and average GPA of all students
SELECT MAX(gpa) AS highest_gpa,
MIN(gpa) AS lowest_gpa,
ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

--Section C, Joins

--Query C1: List student full name, course name, and grade from the three tables
SELECT s.first_name || ' ' || s.last_name AS full_name,
c.course_name,e.grade
FROM enrollments e
INNER JOIN students s ON e.student_id = s.student_id
INNER JOIN courses c ON e.course_id = c.course_id;

--Query C2: List course and department budget
SELECT c.course_name,c.department,d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

--Query C3: List employees names next is their manager's name
--employees with no manager show "no manager"
SELECT e.first_name || ' ' || e.last_name AS employee_name,
CASE
WHEN e.manager_id IS NULL THEN 'No Manager'
WHEN m.employee_id IS NULL THEN 'No Manager'
ELSE m.first_name || ' ' || m.last_name
END AS manager_name
FROM employees e
LEFT JOIN employees m
ON e.manager_id = m.employee_id;

--Query C4: List all students wih no enrollments
SELECT s.first_name || ' ' || s.last_name AS student_name,
s.student_id
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

--Query C5: List department; its manager and number of employees
SELECT d.department_name,
CASE
    WHEN d.manager_id IS NULL THEN 'No Manager'
    ELSE m.first_name || ' ' || m.last_name
END AS manager_name,
COUNT(e.employee_id) AS number_of_employees
FROM departments d
LEFT JOIN employees m
ON d.manager_id = m.employee_id
LEFT JOIN employees e
ON d.department_name = e.department
GROUP BY d.department_id,d.department_name,d.manager_id,m.first_name,m.last_name;


--Section D, Subqueries

--Query D1: Names of students who studies pl/sql programming
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id = (
        SELECT course_id 
        FROM courses 
        WHERE course_code = 'CS202' OR course_name = 'PL/SQL Programming'
    )
);

--Query D2: List every course whose enrollment average is greater than overall average score
SELECT c.course_id, c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score) 
    FROM enrollments e 
    WHERE e.course_id = c.course_id
    )>(
    SELECT AVG(score)    
    FROM enrollments 
);

--Query D3: List the employee with the highest salary in their own department
SELECT e.employee_id, e.first_name || ' ' || e.last_name AS employee_name,
e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(emp.salary)
    FROM employees emp
    WHERE emp.department = e.department
);

--Query D4: List courses with zero enrollment
SELECT 
    course_id,
    course_name,
    course_code
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);

--Section E, Data Definition and Manipulation
 
--Query E1: Adding a new column in student table
ALTER TABLE students 
ADD advisor_id NUMBER 
ADD CONSTRAINT fk_students_advisor 
FOREIGN KEY (advisor_id) REFERENCES employees(employee_id);

--Query E2: Updating salary in engineering department
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

--Query E3a: Verify rows that could be affected by deletion of enrollments with active status,grade c and below 73
SELECT * 
FROM enrollments 
WHERE status = 'Active' 
AND grade = 'C' 
AND score < 73;

--Query E3b:Deletion of the above conditions
DELETE FROM enrollments 
WHERE status = 'Active' 
AND grade = 'C' 
AND score < 73;
  
--Query E4a: Create a view called honor_roll
CREATE OR REPLACE VIEW honor_roll AS
SELECT 
    first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
--Query E4b: Check what is in honor_roll view
SELECT * FROM honor_roll;
--Section F, Bonus section
--Query F1: Rank students by enrollment dates
--We use rank() or dense_rank()
SELECT
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    DENSE_RANK() OVER (
        PARTITION BY enrollment_date
        ORDER BY gpa DESC)
    AS cohort_rank
FROM students;

