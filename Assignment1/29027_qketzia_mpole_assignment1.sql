-- ============================================================
-- INSY 8311 - Assignment 1: SQL Mastery
-- Student: Qketzia Mpole - ID: 29027
-- All queries tested against the XEPDB1 schema (50 students,
-- 15 courses, ~90 enrollments, 40 employees, 6 departments).
-- ============================================================

-- ------------------------------------------------------------
-- SECTION A: Filtering, Sorting, and Expressions
-- ------------------------------------------------------------

-- A1: Select only the three requested columns from STUDENTS, keep
-- rows whose GPA is 3.5 or higher, and sort descending so the
-- highest GPA appears first. GPA is used for the ORDER BY even
-- though it is not part of the displayed column list.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: Filter COURSES on both the department name and the credit
-- count in the WHERE clause to return only 4-credit Computer
-- Science courses. The three columns asked for are listed
-- explicitly.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

-- A3: CASE evaluates the GPA conditions top-down, so the first
-- matching WHEN wins. Honors (>= 3.7) is tested first, then Good
-- (3.0 - 3.69), and everything below 3.0 falls into the ELSE
-- branch as Probation. The new computed column is aliased
-- "standing".
SELECT first_name, last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4: Pattern match the email with LIKE so only addresses ending
-- in @email.com are kept. enrollment_date is compared against a
-- literal DATE (ISO format) to pick everything on or after
-- 1 JAN 2024, then sorted oldest first.
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;

-- ------------------------------------------------------------
-- SECTION B: Aggregation and Grouping
-- ------------------------------------------------------------

-- B1: AVG(salary) is computed per department (GROUP BY
-- department). ROUND(..., 2) trims the long decimals the average
-- produces, and ORDER BY on the aliased average puts the highest
-- paying departments on top.
SELECT department,
       ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- B2: A LEFT JOIN keeps every course even when no ENROLLMENTS row
-- matches, so courses with zero enrollments still appear with a
-- count of 0. The COUNT is per course_id, and the result is
-- ordered from most to least enrolled.
SELECT c.course_name,
       COUNT(e.student_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: Same grouping as B2, but HAVING filters the aggregated
-- result, keeping only course groups whose enrollment count
-- exceeds 5. (WHERE cannot filter aggregate values, hence HAVING.)
SELECT c.course_name,
       COUNT(e.student_id) AS total_enrolled
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.student_id) > 5;

-- B4: The inner join to ENROLLMENTS combined with the
-- WHERE e.score IS NOT NULL guarantees only students with at
-- least one scored enrollment are included. AVG ignores NULLs by
-- itself, but the WHERE also drops students who have no non-NULL
-- score at all. The average is rounded to 1 decimal place.
SELECT s.first_name, s.last_name,
       ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5: MAX, MIN and AVG over the whole STUDENTS table in a single
-- pass with no GROUP BY, each aggregate in its own labelled column
-- as requested.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- ------------------------------------------------------------
-- SECTION C: Joins
-- ------------------------------------------------------------

-- C1: INNER JOIN across ENROLLMENTS, STUDENTS and COURSES. One
-- output row per enrollment: the student's full name is built by
-- concatenation, alongside the course name and the grade earned.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s  ON e.student_id = s.student_id
JOIN courses c   ON e.course_id  = c.course_id;

-- C2: LEFT JOIN from COURSES to DEPARTMENTS on the name columns
-- (courses.department = departments.department_name). The LEFT
-- JOIN keeps courses whose department has no budget row, in which
-- case budget comes back NULL as required.
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- C3: SELF-JOIN: the same EMPLOYEES table appears twice, once as
-- the employee (e) and once as the manager (m), matched on
-- e.manager_id = m.employee_id. A LEFT JOIN keeps employees with
-- no manager, and NVL replaces the NULL with the string
-- 'No Manager'.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- C4: LEFT JOIN from STUDENTS to ENROLLMENTS; students with no
-- enrollments have no matching enrollment row, so their
-- enrollment_id is NULL. That NULL check is the filter for the
-- "missing side" - no subquery used, per the requirement.
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

-- C5: One row per department. DEPARTMENTS is the driving table;
-- it is left-joined to EMPLOYEES twice - once for the manager
-- (manager_id -> employee_id) and once to count staff whose
-- department name matches. GROUP BY collapses the rows to one per
-- department so COUNT(e.employee_id) gives the headcount. Counting
-- only the e rows means the manager join cannot inflate the total.
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;

-- ------------------------------------------------------------
-- SECTION D: Subqueries
-- ------------------------------------------------------------

-- D1: No JOIN keywords anywhere. The inner subquery resolves the
-- course_code 'CS202' to its course_id; the outer subquery turns
-- that into the set of enrolled student_ids; the main query picks
-- the names of the students whose id is IN that set.
SELECT first_name, last_name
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

-- D2: Correlated subquery - for each course the inner AVG(score)
-- is recomputed over that course's own enrollments and compared
-- with the overall AVG(score) across all enrollments (a plain,
-- uncorrelated subquery). Only courses whose per-course average is
-- higher survive the WHERE.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);

-- D3: Correlated subquery: for each employee, the inner query
-- returns the maximum salary within that employee's own
-- department, and only employees paid exactly that maximum are
-- kept. Ties are naturally included since equality is used.
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(salary)
    FROM employees
    WHERE department = e.department
);

-- D4: NOT IN with a subquery. The inner query lists every
-- course_id that appears in ENROLLMENTS; filtering out NULL first
-- is essential because NOT IN behaves as "true" only if no NULL
-- is present in the subquery's result. Courses never enrolled are
-- the ones left over.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);

-- ------------------------------------------------------------
-- SECTION E: Data Definition & Manipulation
-- ------------------------------------------------------------

-- E1: Adds advisor_id to STUDENTS as a NUMBER column with an
-- inline referential constraint pointing at EMPLOYEES.employee_id,
-- so every advisor value must exist as an employee.
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);

-- E2: A 5% raise on salary - multiplying by 1.05 grows the value
-- in place. EMPLOYEES stores the department name in its
-- department column, so the WHERE clause targets Engineering
-- directly.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3 (step 1): SELECT used to confirm which rows the DELETE will
-- affect - enrollments that are Active, graded 'C' and scored
-- below 73. Ran first, eyeballed the row count, then executed the
-- matching DELETE.
SELECT * FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3 (step 2): Same predicate as the confirm SELECT above; removes
-- exactly the rows previewed in step 1.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E4 (step 1): The honor_roll view stores the query definition,
-- not the data: full name (concatenated), GPA and enrollment date
-- for students at 3.7 or above. Oracle accepts the ORDER BY inside
-- the view; listing it here keeps the required descending order
-- when the view is queried later.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4 (step 2): The single check query used to verify the view
-- returns the expected honors students in GPA order.
SELECT * FROM honor_roll;

-- ------------------------------------------------------------
-- SECTION F: Bonus
-- ------------------------------------------------------------

-- F1: DENSE_RANK partitions students by TRUNC(enrollment_date),
-- i.e. one cohort per distinct calendar date, and orders each
-- partition by GPA descending so the top GPA in a cohort is rank 1.
-- TRUNC strips any time component so students enrolled on the same
-- day share a cohort. DENSE_RANK (rather than RANK) means equal
-- GPAs share a rank without skipping the next number.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY TRUNC(enrollment_date) ORDER BY gpa DESC) AS cohort_rank
FROM students;
