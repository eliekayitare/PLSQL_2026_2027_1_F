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
