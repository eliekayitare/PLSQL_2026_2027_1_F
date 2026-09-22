-- INSY 8311 Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Lorie Altessa UGANJE - 28820

----------------------------SECTION A------------------------------------------------------------------------------
-----------A1---------------------------
-- List students with GPA 3.5 or higher, highest first.
-- WHERE filters before any sorting; ORDER BY gpa DESC ranks
-- honor-level students at the top of the result set.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-----------A2---------------------------
-- Find 4-credit Computer Science courses.
-- Both conditions apply to the same row, so a single WHERE ... AND ...
-- is enough; no JOIN is needed since department is a column on courses.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;
-----------A3---------------------------
-- Classify each student's academic standing from their GPA.
-- CASE evaluates its WHEN branches top-to-bottom and stops at the first
-- match, so the >= 3.7 check must come before >= 3.0 or every honors
-- student would fall into 'Good' instead.
SELECT first_name, last_name,
  CASE
    WHEN gpa >= 3.7 THEN 'Honors'
    WHEN gpa >= 3.0 THEN 'Good'
    ELSE 'Probation'
  END AS standing
FROM students;
-----------A4---------------------------
-- Students with an @email.com address who enrolled on/after 2024-01-01.
-- LIKE '%@email.com' matches the domain suffix regardless of the local
-- part; ORDER BY enrollment_date lists earliest enrollees first.
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
--------------------------------------SECTION B-------------------------------------------------------------
-----------B1---------------------------
-- Average salary per department, highest-paid department first.
-- GROUP BY department collapses all rows per department into one;
-- ROUND(..., 2) keeps the average to two decimal places like currency.
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;
------------B2--------------------------
-- Enrollment count per course, including courses nobody has enrolled in.
-- LEFT JOIN (not JOIN) keeps courses with no matching enrollments in the
-- result, and COUNT(e.enrollment_id) correctly returns 0 for them
-- because COUNT ignores the NULLs produced by the unmatched side.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
-----------B3----------------------------
-- Courses with more than 5 enrollments.
-- HAVING filters on the aggregated COUNT after grouping; WHERE can't be
-- used here because the condition depends on a value that only exists
-- once the rows have been grouped and counted.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

----------B4------------------------------
-- Each student's average score across their enrollments, ranked highest
-- first. HAVING COUNT(e.score) > 0 excludes students with no scored
-- enrollments, avoiding a meaningless average over zero rows.
SELECT s.first_name || ' ' || s.last_name AS full_name,
  ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;

---------B5-------------------------------
-- Highest, lowest, and average GPA across the whole student body.
-- No GROUP BY is needed because MAX/MIN/AVG here aggregate every row
-- into a single summary row.
SELECT MAX(gpa) AS highest_gpa,
  MIN(gpa) AS lowest_gpa,
  ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
--------------------------------------SECTION C-------------------------------------------------------------
-----------C1---------------------------
-- Full enrollment detail: student name, course name, and grade together.
-- Two inner JOINs connect enrollments to students and courses; rows
-- without a match on either side are excluded, which is fine since
-- every enrollment is expected to reference a valid student and course.
SELECT s.first_name || ' ' || s.last_name AS full_name,
  c.course_name,
  e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;

-----------C2---------------------------
-- Course name alongside its department's budget.
-- LEFT JOIN keeps every course even if its department string doesn't
-- match any row in departments, surfacing data-quality gaps instead of
-- silently dropping those courses.
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON d.department_name = c.department;

-----------C3---------------------------
-- Each employee paired with their manager's name.
-- employees is joined to itself (aliased e and m) on manager_id =
-- employee_id; LEFT JOIN plus COALESCE handles employees with no
-- manager (manager_id IS NULL) by showing 'No Manager' instead of NULL.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
  COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

-----------C4---------------------------
-- Students who have never enrolled in any course.
-- Classic anti-join: LEFT JOIN students to enrollments, then keep only
-- the rows where the join found nothing (e.enrollment_id IS NULL).
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.enrollment_id IS NULL;

-----------C5---------------------------
-- Per-department manager name and employee headcount.
-- Two LEFT JOINs are needed: one from departments to employees to
-- resolve the manager's name (COALESCE handles no manager), and a
-- second from departments to employees to count staff in that
-- department; GROUP BY collapses each department to one summary row.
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
-- Names of students enrolled in course CS202.
-- The inner query resolves course_code to the matching student_ids via
-- enrollments/courses; the outer query then filters students with
-- student_id IN (...) rather than joining directly.
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
WHERE s.student_id IN (
  SELECT e.student_id
  FROM enrollments e
  JOIN courses c ON c.course_id = e.course_id
  WHERE c.course_code = 'CS202'
);

-----------D2---------------------------
-- Courses whose average score beats the overall average score.
-- One scalar subquery computes each course's average score correlated
-- to the outer c.course_id; a second, uncorrelated scalar subquery
-- computes the single overall average once for comparison.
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
-- The top earner(s) in each department.
-- The subquery is correlated on e2.department = e.department, so for
-- every outer employee row it recomputes the max salary within that
-- same department, and only rows matching that max survive.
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
-- Courses with zero enrollments.
-- NOT IN excludes any course_id that appears in enrollments; the
-- e.course_id IS NOT NULL guard avoids the classic NOT IN + NULL trap
-- where a single NULL in the subquery would make the whole comparison
-- unknown and silently return no rows.
SELECT c.course_name
FROM courses c
WHERE c.course_id NOT IN (
  SELECT e.course_id
  FROM enrollments e
  WHERE e.course_id IS NOT NULL
);
--------------------------------------SECTION E-------------------------------------------------------------
-----------E1---------------------------
-- Add an advisor relationship to students.
-- ALTER TABLE ... ADD introduces a new nullable advisor_id column plus
-- a named FOREIGN KEY constraint so advisor_id must reference a valid
-- employee_id (or remain NULL) going forward.
ALTER TABLE students
ADD (
  advisor_id NUMBER,
  CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id)
    REFERENCES employees (employee_id)
);

-----------E2---------------------------
-- Give every Engineering employee a 5% raise.
-- UPDATE ... SET salary = salary * 1.05 recalculates each matching
-- row's salary from its own current value, so it's safe to run without
-- needing to know each employee's exact prior salary.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-----------E3---------------------------
-- Remove low-performing active enrollments (grade C, score under 73).
-- The SELECT * uses the exact same WHERE clause as the DELETE that
-- follows, so running it first shows precisely which rows are about to
-- be removed before the DELETE actually removes them — a safety check
-- before an irreversible statement.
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
-- Reusable view of honor-roll students (GPA >= 3.7).
-- CREATE OR REPLACE VIEW stores the query definition itself, not a
-- snapshot of data, so honor_roll always reflects the current students
-- table; the SELECT afterward just confirms the view returns the
-- expected rows.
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