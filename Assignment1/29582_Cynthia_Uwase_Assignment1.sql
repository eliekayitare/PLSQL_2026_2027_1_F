-- A1: List students with a GPA of 3.5 or higher,
-- showing their first name, last name, and email,
-- ordered from highest GPA to lowest GPA.

SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: List Computer Science courses that carry 4 credits.
-- Display the course name, course code, and instructor.

SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

  -- A3: Classify every student based on GPA using CASE.
-- GPA 3.7 or higher = Honors, 3.0 to 3.69 = Good,
-- and below 3.0 = Probation.

SELECT first_name,
       last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4: List students whose email domain is email.com
-- and whose enrollment date is on or after 1-JAN-2024.
-- Use enrollment_date from the STUDENTS table.

SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1: Calculate the average salary of employees in each department.
-- Round the average salary to 2 decimal places and order
-- departments from the highest average salary to the lowest.

SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

-- B2: Count the number of students enrolled in each course.
-- Use a LEFT JOIN so courses with zero enrollments are also included.
-- Order the courses from the highest enrollment count to the lowest.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: List courses that have more than 5 enrollments.
-- GROUP BY counts enrollments for each course,
-- and HAVING filters the grouped results.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.course_id) > 5;

-- B4: Calculate the average score for each student.
-- Only include students who have at least one non-NULL score.
-- Round the average score to 1 decimal place.

SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5: Find the highest, lowest, and average GPA
-- across all students in a single query.

SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;