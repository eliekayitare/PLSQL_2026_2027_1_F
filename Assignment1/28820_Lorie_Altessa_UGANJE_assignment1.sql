-- INSY 8311 Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Lorie Altessa UGANJE - 28820

----------------------------SECTION A------------------------------------------------------------------------------
-----------A1---------------------------
-- Students with GPA 3.5+, highest first
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-----------A2---------------------------
-- CS courses worth 4 credits
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

-----------A3---------------------------
-- Standing band per student
-- The >= 3.7 branch is tested first, so >= 3.0 here already means 3.0-3.69.
-- BETWEEN 3.0 AND 3.69 would drop a GPA like 3.695 into 'Probation'.
SELECT first_name, last_name,
  CASE
    WHEN gpa >= 3.7 THEN 'Honors'
    WHEN gpa >= 3.0 THEN 'Good'
    ELSE 'Probation'
  END AS standing
FROM students;

-----------A4---------------------------
-- email.com students enrolled from 2024 on
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
--------------------------------------SECTION B-------------------------------------------------------------
-----------B1---------------------------
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;
------------B2--------------------------

-- LEFT JOIN keeps zero-enrollment courses.
-- COUNT(e.enrollment_id) rather than COUNT(*): on an unmatched course the
-- joined enrollment columns are NULL, so COUNT(*) would report 1 instead of 0.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
-----------B3----------------------------
-- Only courses with more than 5 enrollments.
-- Grouping on course_id (not just the name) so two courses sharing a name
-- are not collapsed into one row; the name is carried along for display.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

----------B4------------------------------
-- Average score per student, 1 decimal place.
-- HAVING COUNT(e.score) > 0 keeps only students with at least one non-NULL
-- score (COUNT on a column ignores NULLs, and so does AVG).
-- Grouped by student_id so two students with the same name stay separate.
SELECT s.first_name || ' ' || s.last_name AS full_name,
  ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;

---------B5-------------------------------
-- Highest, lowest and average GPA in a single row.
-- MAX/MIN/AVG over the same table need no GROUP BY since they collapse
-- the whole table into one row; ROUND(,2) only applies to the average.
SELECT MAX(gpa) AS highest_gpa,
  MIN(gpa) AS lowest_gpa,
  ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

--------------------------------------SECTION C-------------------------------------------------------------
-----------C1---------------------------
-- Every enrollment as student full name, course name, grade.
-- Inner join across enrollments -> students -> courses; inner join is fine
-- here since the task wants "all enrollments", and every enrollment row is
-- expected to have both a student and a course.
SELECT s.first_name || ' ' || s.last_name AS full_name,
  c.course_name,
  e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;

-----------C2---------------------------
-- Every course with its department's budget.
-- Match on courses.department = departments.department_name (a name, not an
-- id). LEFT JOIN so a course keeps its row even if no department record
-- matches, leaving budget NULL instead of dropping the course.
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON d.department_name = c.department;

-----------C3---------------------------
-- Self-join on employees: each employee next to their manager's name.
-- e = the employee row, m = that same table used as the manager row,
-- joined on e.manager_id = m.employee_id. LEFT JOIN keeps employees with no
-- manager (manager_id IS NULL) instead of losing them, and COALESCE swaps
-- the resulting NULL name for 'No Manager'.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
  COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

-----------C4---------------------------
-- Students with zero enrollments, via a JOIN (no subquery), as required.
-- LEFT JOIN students to enrollments, then keep only the rows where the
-- enrollment side came back NULL -- i.e. no matching enrollment existed.
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.enrollment_id IS NULL;

-----------C5---------------------------
-- One row per department: its manager's name and its employee headcount.
-- Two separate LEFT JOINs to employees: m resolves the manager via
-- departments.manager_id, e resolves rank-and-file staff via
-- employees.department matching departments.department_name.
-- GROUP BY includes d.manager_id (not just the manager's name) so two
-- departments would only merge if they truly shared a manager id.
SELECT d.department_name,
  COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
  COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.manager_id, m.first_name, m.last_name
ORDER BY d.department_name;

--------------------------------------SECTION D-------------------------------------------------------------
-----------D1---------------------------
-- Names of students enrolled in "PL/SQL Programming" (CS202), via a
-- subquery (not a join): the inner query resolves CS202's enrollment
-- student_ids, the outer query keeps students whose id is IN that list.
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
WHERE s.student_id IN (
  SELECT e.student_id
  FROM enrollments e
  JOIN courses c ON c.course_id = e.course_id
  WHERE c.course_code = 'CS202'
);

-----------D2---------------------------
-- Courses whose average score beats the overall average.
-- The correlated subquery (WHERE e.course_id = c.course_id) recomputes
-- AVG(score) per outer course row; a second, uncorrelated subquery gives
-- the single overall average to compare against.
SELECT c.course_name
FROM courses c
WHERE (
  SELECT AVG(e.score)
  FROM enrollments e
  WHERE e.course_id = c.course_id
) > (
  SELECT AVG(score) FROM enrollments
);

-----------D3---------------------------
-- Employee(s) earning their own department's top salary.
-- Correlated subquery: for each outer employee e, find MAX(salary) among
-- employees e2 in that same department, then keep e only if e.salary
-- equals that max (so ties all show up, not just one row).
SELECT e.first_name || ' ' || e.last_name AS employee_name,
  e.department,
  e.salary
FROM employees e
WHERE e.salary = (
  SELECT MAX(e2.salary)
  FROM employees e2
  WHERE e2.department = e.department
);

-----------D4---------------------------
-- Courses that have never had a single enrollment, using IN (course_id
-- NOT IN the subquery of enrolled course_ids). The IS NOT NULL guard on
-- the subquery matters: if enrollments.course_id ever held a NULL, NOT IN
-- would silently match nothing at all, since x <> NULL is unknown for
-- every x.
SELECT c.course_name
FROM courses c
WHERE c.course_id NOT IN (
  SELECT e.course_id
  FROM enrollments e
  WHERE e.course_id IS NOT NULL
);

--------------------------------------SECTION E-------------------------------------------------------------
-----------E1---------------------------
-- Add advisor_id to students, referencing employees(employee_id).
-- Column and foreign key are added in one ALTER TABLE call.
ALTER TABLE students
ADD (
  advisor_id NUMBER,
  CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id)
    REFERENCES employees (employee_id)
);

-----------E2---------------------------
-- Give every Engineering employee a 5% raise.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-----------E3---------------------------
-- Confirm the target rows first, then delete the same set.
-- SELECT * to preview exactly what the DELETE's WHERE clause will remove.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-----------E4---------------------------
-- View of honor-roll students (GPA >= 3.7), ordered by GPA descending.
CREATE OR REPLACE VIEW honor_roll AS
SELECT s.first_name || ' ' || s.last_name AS full_name,
  s.gpa,
  s.enrollment_date
FROM students s
WHERE s.gpa >= 3.7
ORDER BY s.gpa DESC;

-- Check the view.
SELECT * FROM honor_roll;

--------------------------------------SECTION F (BONUS)-----------------------------------------------------
-----------F1---------------------------
-- Rank students by GPA within their enrollment-date cohort.
-- PARTITION BY enrollment_date restarts the ranking for each distinct
-- enrollment date; RANK() (not DENSE_RANK()) leaves gaps after ties, e.g.
-- two students tied for 1st push the next student to rank 3.
SELECT s.first_name || ' ' || s.last_name AS full_name,
  s.enrollment_date,
  s.gpa,
  RANK() OVER (PARTITION BY s.enrollment_date ORDER BY s.gpa DESC) AS gpa_rank
FROM students s
ORDER BY s.enrollment_date, gpa_rank;
