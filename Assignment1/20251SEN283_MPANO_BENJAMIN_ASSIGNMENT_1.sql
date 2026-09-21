-- A1
SELECT first_name, last_name, email FROM students WHERE gpa>=3.5 ORDER BY gpa DESC;

--A2

SELECT course_name, course_code, instructor FROM courses WHERE department='Computer Science' AND credits=4;

-- A3

SELECT first_name, last_name,
CASE
WHEN GPA >= 3.7 THEN 'HONORS'
WHEN GPA >= 3.0 AND GPA <= 3.9 THEN 'GOOD'
WHEN GPA <= 3.0 THEN 'PROBATION'
ELSE 'INVALID'
END AS GPA_CATEGORY
FROM STUDENTS;

-- A4

SELECT first_name, last_name, enrollment_date, email FROM students WHERE email LIKE '%email.com' AND enrollment_date >= DATE '2024-01-01';

-- B1







