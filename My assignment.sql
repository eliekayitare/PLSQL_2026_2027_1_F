DESC students;
SELECT *
FROM students;
-- A1: List the first name, last name, and email of all students
-- with a GPA of 3.5 or higher, ordered from highest to lowest GPA.
SELECT first_name,last_name,email FROM students WHERE gpa >= 3.5
ORDER BY gpa DESC;
-- A2: List all Computer Science courses that carry 4 credits.
-- Display the course name, course code, and instructor.
SELECT course_name, course_code, instructor FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
  -- A3: Classify every student according to GPA using CASE.
-- GPA 3.7 or higher = Honors.
-- GPA from 3.0 to 3.69 = Good.
-- GPA below 3.0 = Probation.
SELECT first_name || ' ' || last_name AS student_name,CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;
-- A4: List students whose email domain is email.com
-- and whose enrollment date is on or after 1 January 2024.
-- The enrollment_date is taken from the STUDENTS table.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM students
WHERE LOWER(email) LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

DESC employees;
DESC departments;
-- B1: Calculate the average salary of employees
-- for each department. The average salary is rounded
-- to two decimal places and departments are ordered
-- from the highest average salary to the lowest.

SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY average_salary DESC;

DESC enrollments;
DESC courses;

-- B2: Show every course and the number of students enrolled
-- in each course, including courses with zero enrollments.
-- Results are ordered from the highest enrollment count
-- to the lowest.

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: List courses that have more than 5 enrollments.
-- HAVING is used to filter the grouped courses
-- after counting their enrollments.

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

-- B4: Calculate the average score for each student
-- across their enrollments. Only students with at least
-- one non-NULL score are included. The average is rounded
-- to one decimal place.

SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
GROUP BY s.student_id,
         s.first_name,
         s.last_name
HAVING COUNT(e.score) > 0
ORDER BY student_name;

-- B5: Find the highest, lowest, and average GPA
-- across all students in a single query.

SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1: List every enrollment with the student's full name,
-- course name, and grade using inner joins across
-- STUDENTS, ENROLLMENTS, and COURSES.

SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
INNER JOIN students s
        ON e.student_id = s.student_id
INNER JOIN courses c
        ON e.course_id = c.course_id;
        
-- C2: List every course together with the budget
-- of the department that offers it.
-- LEFT JOIN ensures courses without a matching
-- department are still included.

SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
       ON c.department = d.department_name;
       
-- C3: List every employee together with their manager.
-- A self-join is used because both the employee and manager
-- are stored in the EMPLOYEES table.
-- Employees without a manager are displayed as 'No Manager'.

SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
           WHEN m.employee_id IS NULL THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM employees e
LEFT JOIN employees m
       ON e.manager_id = m.employee_id;
       
-- C4: List students who have no enrollments.
-- LEFT JOIN keeps all students, and students with
-- no matching enrollment are identified by NULL.

SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
       ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: List each department with its manager's full name
-- and the number of employees in the department.
-- LEFT JOIN ensures departments with zero employees
-- are also included.

SELECT d.department_name,
       CASE
           WHEN m.employee_id IS NULL THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
       ON d.manager_id = m.employee_id
LEFT JOIN employees e
       ON d.department_name = e.department
GROUP BY d.department_id,
         d.department_name,
         m.employee_id,
         m.first_name,
         m.last_name
ORDER BY employee_count DESC;

-- D1: List the names of students enrolled in
-- PL/SQL Programming (course code CS202).
-- Subqueries are used instead of joins.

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

-- D2: List courses whose average enrollment score
-- is above the overall average score across all enrollments.
-- A correlated subquery is used to calculate each course's average.

SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
);

-- D3: Find the highest-paid employee in each department.
-- A correlated subquery is used to compare each employee's
-- salary with the maximum salary in that employee's department.

SELECT e.first_name,
       e.last_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
)
ORDER BY e.department;

-- D4: List the names of courses that have never had
-- a single enrollment, using IN with a subquery.

SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);

SELECT column_name
FROM user_tab_columns
WHERE table_name = 'STUDENTS'
  AND column_name = 'ADVISOR_ID';
  
-- E1: Add advisor_id to STUDENTS and create a
-- foreign key referencing EMPLOYEES(employee_id).

ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);

-- E2: Check the current salaries of Engineering employees
-- before applying the 5% salary increase.

SELECT employee_id,
       first_name,
       last_name,
       department,
       salary
FROM employees
WHERE department = 'Engineering';
-- E2: Increase the salary of all Engineering employees by 5%.

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

COMMIT;
SELECT employee_id,
       first_name,
       last_name,
       department,
       salary
FROM employees
WHERE department = 'Engineering';

-- E3: Check enrollments that will be deleted.
-- Status must be Active and grade must be C.

SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C';
-- E3: Delete active enrollments with grade C.

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C';

COMMIT;

-- E4: Create the honor roll view.

CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
-- E4: Check the honor roll view.

SELECT *
FROM honor_roll;

-- F1: Rank students by GPA within their enrollment-date cohort.

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS rank
FROM students
ORDER BY enrollment_date, rank;