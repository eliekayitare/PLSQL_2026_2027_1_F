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