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
