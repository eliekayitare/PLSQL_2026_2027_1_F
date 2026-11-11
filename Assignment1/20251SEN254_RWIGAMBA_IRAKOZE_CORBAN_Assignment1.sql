names :rwigamba irakoze corban

SECTION A: Filtering, Sorting, and Expressions (15 pts)
-- ============================================================
--a1  the questions says List the first name, last name, and email of all students with a GPA of 3.5 or higher,
--ordered from highest to lowest GP
--Here we are using select statement to retrieve data  from  students table and where is used for filtering  the we sort our data using order by
-- in order to get what are asked in this question

SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

--A2 . List all courses in the "Computer Science" department that carry 4 credits, showing
--  here there is a use of select statement to retrieve data from table courses an we use where to filter our data in addition with AND
-- where this and operator is used  to retrieve data where two conditions are met which is department = 'Computer Science' and credits = 4
course name, course code, and instructor.
SELECT course_name, course_ccoursrode, instructor
FROM courses
WHERE department = 'Computer Science'
AND credits = 4;

-- A3 . Using CASE, produce a report of every student's name and a new column standing that
--shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything
--below 3.0.
-- first of all we are using select statement to retrieve data from students table  and we use case statement in to evaluate different conditions
-- with involvment of creating a new column called standing which will be invlolving all conditions that are mentioned in the question
-- and we use string concatenation operator to combines two names as one
SELECT first_name || ' ' || last_name AS full_name,
gpa,
CASE
WHEN gpa >= 3.7 THEN 'Honors'
WHEN gpa >= 3.0 THEN 'Good'
ELSE 'Probation'
END AS standing
FROM students;

--A4  List all students whose email domain is email.com and who enrolled on or after 1-
--JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date
--rom STUDENTS, not ENROLLMENTS.)
 -- we use select to retrieve data froms students  and then we use where to filter our data based 
 -- based on email and enrlolment date with invlovement of like '%@email.com' to match the string that end with this domain
 -- and we use order by to sort our data based on enrollment date
 SELECT first_name || ' ' || last_name AS full_name,
enrollment_date
FROM students
WHERE email LIKE '%email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
  
  --Section B: Aggregation and Grouping (20 pts)

-- B1  NAME and Average salary per department, rounded to 2 decimals, highest first.
-- we use select  statement to data retrieval from employees table  and we use group our data based on department
-- and we use avg function to calculate average salary of all employees in each department and we use round function to round our data to 2 decimals
    SELECT department,
    ROUND(AVG(salary), 2) AS avg_salary
    FROM employees
    GROUP BY department
    ORDER BY avg_salary DESC;
--B2. Show each course's course name and how many students are enrolled in it  count 
--rows in enrollments per course_id  including zero enrollments and order from highes to the lowest
--LEFT JOIN keeps every course even when there's no matching ENROLLMENTS row;
-- COUNT(e.enrollment_id) only counts actual matches, so unmatched courses get 0.
SELECT c.course_name,
COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;
--B3 Using HAVING, list only the courses that have more than 5 enrollments
--  use of select statement to retrieve data  from  courses table and we use join  to combine data of enrollments and one of courses
--and we group our data based on course name and we use having to filter our data based on the condtion 
-- where enrollment count is greater than 5 and we order enrollment count in descending order
SELECT c.course_name,
COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;
--B4  Average score across their enrollments per student with their full names, only students with >=1 non-null score and roud average to 1.
-- use of select statement to select data from the table we joined by use of join statement 
--to combine data from students and enrollments tablewe use avg function to calculate average score of each student and we use round function to round our data to 1 decimal as avg_score we use where to filter data where score is  nt=otnull and we group our data based on student id student firstname and student lastname
-- we use avg function to calculate average score and and order by average score in descending order
SELECT s.first_name || ' ' || s.last_name AS full_name,
ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY avg_score DESC;

--B5. Find the highest, lowest, and average GPA across all students in a single query, each
-- in its own labeled column.
-- use of select statement to retrieve data from students table and we use max function to get the highest gpa and min function
-- to get the lowest gpa and avg function to get the average gpa in its own labeled columns
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       AVG(gpa) AS average_gpa
FROM students;

-- SECTION C: JOINS
--C1
--List each enrollment as: student full name, course name, and grade. For all enrollments,
--using an inner join across the three relevant tables.


SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c  ON e.course_id = c.course_id;
--C2
--list every course together with the department's budget for the department that offers
--it (match on courses.department to departments.department_name). Include courses even if no
--matching department budget is found by use a select  and left join to combine data from courses and departments table and we use on to match the data based on department and department name

SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;
--C3
-- by use of select statement to retrieve data from employees 
--table and we use left join to combine data from employees table with itself and we use on to match the data based on manager id and employee id and we use nvl function to replace null values with 'No Manager' for employees with no manager
-- C3: Self-join - employee name next to their manager's name
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL2(m.employee_id, m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;
--C4
--List all students who have no enrollments at all (use a JOIN and filter for the missing
--side; do not use a subquery here).
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

--C5
--List every department along with the name of its manager (join
--DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in
--that department (from EMPLOYEES.department matching by name). One row per department
-- 
SELECT d.department_name,
       NVL2(m.employee_id, m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(DISTINCT e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, m.employee_id, m.first_name, m.last_name
ORDER BY d.department_name;


 -- ============================================================
-- SECTION D: Subqueries (20 pts)
 --============================================================
--D1
--Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL
--Programming" (course code CS202).

 SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT e.student_id
    FROM enrollments e
    JOIN courses c ON e.course_id = c.course_id
    WHERE c.course_code = 'CS202'
);
--D2
--Using a correlated subquery, list every course whose average enrollment score is above
--the overall average score across all enrollments. and  where to filter with the join
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score) FROM enrollments
);
--D3
-- find the highest paid employee in each department with their namme, department, and salary. 
--Use a correlated subquery to find the maximum salary per department.
SELECT first_name || ' ' || last_name AS employee_name,
       department,
       salary
FROM employees e1
WHERE salary = (
    SELECT MAX(salary)
    FROM employees e2
    WHERE e2.department = e1.department
);
--D4 
-- this Using IN with a subquery, list the names of courses that have never had a single
--enrollment so this return no rows because very course in your COURSES table has at least one row in ENROLLMENTS
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id FROM enrollments WHERE course_id IS NOT NULL
);

-- ============================================================
-- SECTION E: Data Definition & Manipulation (15 pts)
-- ============================================================

--e1 . Add a new column advisor_id NUMBER to the STUDENTS table, referencing
--employees(employee_id). Write the ALTER TABLE statement (do not just describe it).

ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);

--e2
-- This is an UPDATE statement that raises the salary of every employee in the
-- "Engineering" department by 5%
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- write is a DELETE statement that removes all enrollments with status = 'Active' and a
--grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you
--used to confirm which rows would be affected (include both in your submission)

Step 1: SELECT first to confirm exactly which rows will be affected.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
 
-- Step 2: DELETE using the identical WHERE clause once the SELECT looks right.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

--e4
--View of students with GPA >= 3.7, ordered by GPA descending.

-- Create the honor roll view
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
 ============================================================
-- SECTION F: Bonus (up to 5 pts)
-- ============================================================
--f1
--Rank students by GPA within their enrollment_date cohort.
--PARTITION BY resets the ranking for each distinct enrollment_date;
-- ORDER BY gpa DESC within each partition determines the rank.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;