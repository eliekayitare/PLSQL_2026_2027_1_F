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

SELECT ROUND(AVG(salary),2) AS average_salary, department FROM employees GROUP BY department ORDER BY AVG(salary) DESC;

-- B2
SELECT c.course_name as course, COUNT(e.course_id) as enrollment_count FROM courses c LEFT JOIN enrollments e ON c.course_id=e.course_id GROUP BY c.course_id, c.course_name ORDER BY enrollment_count DESC;

-- B3

SELECT c.course_name as course, COUNT(e.course_id) as enrollment_count FROM courses c LEFT JOIN enrollments e ON c.course_id=e.course_id GROUP BY c.course_id, c.course_name HAVING COUNT(e.course_id)>5;

--B4
SELECT s.first_name || ' ' || s.last_name as FULLNAMES, ROUND(AVG(e.score),1) as average_score FROM students s JOIN enrollments e ON s.student_id=e.student_id  GROUP BY s.student_id, s.first_name, s.last_name HAVING AVG(e.score) IS NOT NULL ORDER BY average_score DESC;

-- B5

SELECT MAX(GPA) as aximum_average, MIN(GPA) as minimum_average FROM students;





