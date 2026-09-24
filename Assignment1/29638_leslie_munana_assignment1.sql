-- =====================================================
-- INSY 8311 - Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Student: Munana Leslie
-- ID: 29638
-- Schema: lecturer @ XEPDB1
-- =====================================================

-- ---------- SECTION A: Filtering, Sorting, Expressions ----------

-- A1: Students with GPA 3.5 or higher, DESC order.
-- >= keeps students who have exactly 3.5., gpa is only used for sorting.
SELECT first_name,
       last_name,
       email
FROM   students
WHERE  gpa >= 3.5
ORDER  BY gpa DESC;

-- A2: Computer Science courses that carry 4 credits.
-- Both conditions must be true, so they are joined with AND.
SELECT course_name,
       course_code,
       instructor
FROM   courses
WHERE  department = 'Computer Science'
AND    credits = 4;

-- A3: Standing for every student using CASE.
-- CASE checks top to bottom, so the second WHEN only sees GPAs below 3.7.

SELECT first_name || ' ' || last_name AS student_name,
       CASE
         WHEN gpa >= 3.7 THEN 'Honors'
         WHEN gpa >= 3.0 THEN 'Good'
         ELSE 'Probation'
       END AS standing
FROM   students;

-- A4: Students with an @email.com address who enrolled on or after 1 Jan 2024.
-- enrollment_date is taken from STUDENTS, so no join is needed.
-- DATE '2024-01-01' is a fixed date format.

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM   students
WHERE  email LIKE '%@email.com'
AND    enrollment_date >= DATE '2024-01-01'
ORDER  BY enrollment_date;

-- ---------- SECTION B: Aggregation and Grouping ----------

-- B1: Average salary per department, rounded to 2 decimals, highest first.
-- LEFT JOIN lists all  departments including those with no employees for example the English department
-- NULLS LAST tells Oracle to put NULL rows at the end, so the order is really highest to lowest, with the empty one at the bottom

SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS avg_salary
FROM   departments d
LEFT   JOIN employees e
       ON e.department = d.department_name
GROUP  BY d.department_name
ORDER  BY avg_salary DESC NULLS LAST;

-- B2: Number of enrollments per course, including courses with none.
-- LEFT JOIN keeps courses without enrollments.
-- COUNT(e.enrollment_id) counts real enrollments only, so empty courses show 0.

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM   courses c
LEFT   JOIN enrollments e
       ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_name
ORDER  BY enrollment_count DESC, c.course_name;

-- B3: Courses with more than 5 enrollments.
-- An aggregate cannot be filtered in WHERE, so the condition is in HAVING.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM   courses c
JOIN   enrollments e
       ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER  BY enrollment_count DESC, c.course_name;

-- B4: Average score per student, rounded to 1 decimal.
-- WHERE score IS NOT NULL removes ungraded enrollments, so only students
-- with at least one real score appear.

SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1)             AS avg_score
FROM   students s
JOIN   enrollments e
       ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY student_name;

-- B5: Highest, lowest and average GPA in one row.
-- With no GROUP BY, the whole table is treated as one group.
SELECT MAX(gpa)           AS highest_gpa,
       MIN(gpa)           AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM   students;

-- ---------- SECTION C: Joins ----------

-- C1: Every enrollment as student name, course name and grade.
-- ENROLLMENTS links STUDENTS and COURSES, so it is joined to both (inner joins).
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
ORDER  BY student_name, c.course_name;

-- C2: Every course with the budget of its department.
-- LEFT JOIN keeps a course even if no department matches.
-- The match is by name because COURSES has no department_id.

SELECT c.course_name,
       c.department,
       d.budget AS department_budget
FROM   courses c
LEFT   JOIN departments d
       ON d.department_name = c.department
ORDER  BY c.department, c.course_name;

-- C3: Each employee next to their manager (self-join on EMPLOYEES).
-- LEFT JOIN keeps employees with no manager. The CASE tests the manager's id,
-- because joining two NULL names with || gives a space, not NULL.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
         WHEN m.employee_id IS NULL THEN 'No Manager'
         ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM   employees e
LEFT   JOIN employees m
       ON m.employee_id = e.manager_id
ORDER  BY e.employee_id;

-- C4: Students with no enrollments, using a join and no subquery.
-- After the LEFT JOIN, a student with no enrollment has NULL in enrollment_id.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       s.email
FROM   students s
LEFT   JOIN enrollments e
       ON e.student_id = s.student_id
WHERE  e.enrollment_id IS NULL;

-- C5: One row per department with its manager's name and number of employees.
-- First LEFT JOIN finds the manager, second LEFT JOIN finds the employees.
-- COUNT(emp.employee_id) counts real employees only, so English shows 0.
SELECT d.department_name,
       CASE
         WHEN m.employee_id IS NULL THEN 'No Manager'
         ELSE m.first_name || ' ' || m.last_name
       END AS manager_name,
       COUNT(emp.employee_id) AS employee_count
FROM   departments d
LEFT   JOIN employees m
       ON m.employee_id = d.manager_id
LEFT   JOIN employees emp
       ON emp.department = d.department_name
GROUP  BY d.department_id, d.department_name,
          m.employee_id, m.first_name, m.last_name
ORDER  BY d.department_id;

-- ---------- SECTION D: Subqueries ----------

-- D1: Students enrolled in PL/SQL Programming (CS202), using subqueries only.
-- The innermost query finds the course_id from the course code, the middle
-- query finds the students in that course, and the outer query gets their names.
-- IN is used because the middle query returns many rows.
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM   students s
WHERE  s.student_id IN (
         SELECT e.student_id
         FROM   enrollments e
         WHERE  e.course_id = (SELECT c.course_id
                               FROM   courses c
                               WHERE  c.course_code = 'CS202'))
ORDER  BY student_name;

-- D2: Courses whose average score is above the overall average score.
-- The first subquery is correlated: it uses c.course_id from the outer query,
-- so it works out the average for each course. The second gives the overall average.
SELECT c.course_name,
       c.course_code
FROM   courses c
WHERE  (SELECT AVG(e.score)
        FROM   enrollments e
        WHERE  e.course_id = c.course_id)
       >
       (SELECT AVG(score) FROM enrollments)
ORDER  BY c.course_name;

-- D3: Employees with the highest salary in their own department.
-- The correlated subquery finds the maximum salary for the current row's
-- department. Using = keeps everyone if two people tie.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM   employees e
WHERE  e.salary = (SELECT MAX(e2.salary)
                   FROM   employees e2
                   WHERE  e2.department = e.department)
ORDER  BY e.department;

-- D4: Courses that have never had an enrollment, using a subquery with NOT IN.
-- IS NOT NULL inside the subquery stops a NULL from making NOT IN return nothing.
SELECT c.course_name,
       c.course_code
FROM   courses c
WHERE  c.course_id NOT IN (SELECT e.course_id
                           FROM   enrollments e
                           WHERE  e.course_id IS NOT NULL)
ORDER  BY c.course_name;

-- ---------- SECTION E: Data Definition and Manipulation ----------

-- E1: Add advisor_id to STUDENTS as a foreign key to EMPLOYEES(employee_id).
-- The column and the named constraint are created in one ALTER TABLE.
-- Existing students get NULL, since no advisor is assigned yet.
ALTER TABLE students
  ADD (advisor_id NUMBER,
       CONSTRAINT fk_students_advisor
         FOREIGN KEY (advisor_id) REFERENCES employees (employee_id));

-- E2: Give every Engineering employee a 5% raise.
-- One UPDATE changes all matching rows at once, so no loop is needed.
UPDATE employees
SET    salary = salary * 1.05
WHERE  department = 'Engineering';
COMMIT;

-- E3 (step 1): Preview the rows the DELETE will remove.
-- Active enrollments with grade C and a score below 73.
SELECT *
FROM   enrollments
WHERE  status = 'Active'
AND    grade  = 'C'
AND    score  < 73;

-- E3 (step 2): Delete exactly those rows, using the same WHERE clause as the preview.
DELETE FROM enrollments
WHERE  status = 'Active'
AND    grade  = 'C'
AND    score  < 73;
COMMIT;

-- E4 (step 1): View of students with GPA 3.7 or higher, best GPA first.
-- CREATE OR REPLACE lets the statement be run again without an error.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM   students
WHERE  gpa >= 3.7
ORDER  BY gpa DESC, last_name, first_name;

-- E4 (step 2): Check the view.
SELECT * FROM honor_roll;

-- ---------- SECTION F: Bonus ----------

-- F1: Rank students by GPA within their enrollment cohort.
-- PARTITION BY enrollment_date starts a new ranking for each enrollment date.
-- RANK() gives tied GPAs the same rank and then skips the next number.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date
                    ORDER BY gpa DESC) AS gpa_rank
FROM   students
ORDER  BY enrollment_date, gpa_rank, last_name;
