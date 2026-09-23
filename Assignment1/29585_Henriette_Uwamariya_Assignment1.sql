--SECTION A

-- Query A1: Filter students with GPA >= 3.5 and sort descending by GPA
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- Query A2: Filter courses in the Computer Science department having 4 credits
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;



  -- Query A3: Classify student standing dynamically using a conditional CASE expression
SELECT 
    first_name || ' ' || last_name AS student_name,
    gpa,
    CASE 
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;



-- Query A4: Filter students by email pattern matching and enrollment date
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;


-- 