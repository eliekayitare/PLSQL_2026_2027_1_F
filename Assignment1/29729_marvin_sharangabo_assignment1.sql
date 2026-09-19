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





-- 
-- SECTION B: Aggregation and Grouping
-- 

-- B1: Calculate average salary per department rounded to 2 decimal places, ordered descending.
SELECT 
    d.department_name, 
    round(avg(e.salary), 2) AS Average_Salary
FROM departments d
JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name
ORDER BY Average_Salary DESC;
 


-- B2: Count total student enrollments per course including courses with zero enrollments, ordered descending.
SELECT 
    c.course_name, count(e.enrollment_id) AS Total_Enrollments
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY Total_Enrollments DESC;
 

-- B3: List courses with more than 5 enrollments using HAVING.
SELECT c.course_name, COUNT(*) AS Total_Enrollments 
FROM courses c 
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(*) > 5;


-- B4: Calculate average score rounded to 1 decimal place per student, ignoring students without non-NULL scores.
SELECT 
    s.first_name || ' ' || s.last_name AS Full_name, 
    round(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;


-- B5: Find the maximum, minimum, and average GPA across all students in a single query with column aliases.
SELECT 
    MAX(gpa) AS Highest_gpa, 
    MIN(gpa) AS Lowest_gpa, 
    AVG(gpa) AS Average_gpa
FROM students;
