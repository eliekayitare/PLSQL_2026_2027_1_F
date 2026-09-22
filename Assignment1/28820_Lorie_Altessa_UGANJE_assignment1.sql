-- INSY 8311 Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Lorie Altessa UGANJE - 28820

----------------------------SECTION A------------------------------------------------------------------------------
-----------A1---------------------------
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-----------A2---------------------------
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;
-----------A3---------------------------
SELECT first_name, last_name,
  CASE
    WHEN gpa >= 3.7 THEN 'Honors'
    WHEN gpa >= 3.0 THEN 'Good'
    ELSE 'Probation'
  END AS standing
FROM students;
-----------A4---------------------------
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
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
-----------B3----------------------------
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

----------B4------------------------------
SELECT s.first_name || ' ' || s.last_name AS full_name,
  ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;

---------B5-------------------------------
SELECT MAX(gpa) AS highest_gpa,
  MIN(gpa) AS lowest_gpa,
  ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
