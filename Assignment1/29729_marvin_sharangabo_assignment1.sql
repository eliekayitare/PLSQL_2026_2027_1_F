-- Section A, Filtering Sorting and Expressions.

-- Query A1: Select first name, last name, and email for students with a GPA 
-- of 3.5 or higher and results are in descending order by GPA.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- Query A2: Displays course name, course code and instructor 
-- of courses carrying exactly 4 credits in the  computer science department.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;



 -- Query A3: Use a conditional CASE statement to categorize students into
--  ('Honors', 'Good', or 'Probation') based on their GPA.
-- For students with gpa that higher than 3.7, they fall into Honors category
-- for students with gpa between 3.69 and 3.0, they fall into Good category
-- for Students below 3.0 fall under Probation.
SELECT 
    first_name || ' ' || last_name AS Names,
    gpa,
    CASE 
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa <= 3.69 and gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS Standing
FROM students;



-- Query A4: Filter students registered with the 'email.com' domain who enrolled 
-- on or after January 1, 2024, using enrollment_date from the STUDENTS table.
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;



