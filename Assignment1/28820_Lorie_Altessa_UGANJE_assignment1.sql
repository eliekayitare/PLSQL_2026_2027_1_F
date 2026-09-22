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
