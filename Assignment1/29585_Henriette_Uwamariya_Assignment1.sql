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


-- SECTION B

-- Query B1: Calculate average salary by department rounded to 2 decimal places 

SELECT 
    department_name,
    ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department_name
ORDER BY avg_salary DESC;

-- Query B2: Count enrollments per course including zero-enrollment courses using LEFT JOIN
SELECT 
    c.course_name,
    COUNT(e.enrollment_id) AS student_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY student_count DESC;


-- Query B3: Filter course aggregations using HAVING to display courses with > 5 enrollments
SELECT 
    c.course_name,
    COUNT(e.enrollment_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;


-- Query B4: Calculate student average score rounded to 1 decimal place, ignoring NULL scores
SELECT 
    s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;



-- highest, lowest, and average(MAX, MIN, AVG )GPA across all students
SELECT 
    MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;




