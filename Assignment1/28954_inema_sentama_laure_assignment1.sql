-- A1: Select students whose GPA is 3.5 or higher.
-- ORDER BY sorts the students from the highest GPA to the lowest GPA.
SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-- A2: Select 4-credit courses offered by the Computer Science department.
-- The WHERE clause filters by department and credit hours.
SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
  -- A3: Classify every student according to their GPA.
-- CASE checks the GPA and assigns the appropriate academic standing.
SELECT first_name,
       last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;
-- A4: Find students whose email address uses the email.com domain
-- and whose enrollment date is on or after January 1, 2024.
-- The enrollment_date comes from the STUDENTS table.
SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1: Calculate the average salary of employees in each department.
-- AVG() calculates the average salary, ROUND() limits it to 2 decimal places,
-- and GROUP BY creates one result for each department.

SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

-- B2: Count the number of enrollment records for each course.
-- A LEFT JOIN ensures that courses with no enrollments are also displayed.
-- COUNT(e.course_id) counts only matching enrollment rows.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: List courses that have more than 5 enrollment records.
-- GROUP BY creates one group for each course, while HAVING filters
-- the grouped results based on the enrollment count.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.course_id) > 5
ORDER BY enrollment_count DESC;

-- B4: Calculate each student's average enrollment score.
-- The INNER JOIN excludes students with no enrollments.
-- AVG(score) automatically ignores NULL scores.
-- GROUP BY creates one result for each student.

SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY full_name;

-- B5: Find the highest, lowest, and average GPA among all students.
-- MAX() returns the highest GPA, MIN() returns the lowest GPA,
-- and AVG() calculates the overall average GPA.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
