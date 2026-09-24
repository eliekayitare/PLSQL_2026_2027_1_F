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


-- Section B, Aggregation and Groupings

--QUERY B1: Department names and average salary
--round to 2 decimal places
--order by average salary descending
SELECT d.department_name,
ROUND(AVG(e.salary), 2) AS avg_salary
FROM employees e
JOIN departments d ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY avg_salary DESC;

--Query B2: Course's names and number of student enrolled in each course
--including courses with zero enrollments
-- orde course count by descending order
SELECT c.course_name,
COUNT(e.enrollment_id) AS number_of_students
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY number_of_students DESC;

--Query B3: Listing courses that has more than 5 enrollments
SELECT c.course_name,
COUNT(e.enrollment_id) AS number_of_students
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id)>5;

--Query B4: Show names and average score of each student
--INclude students who have at least one enrollment with a non-NULL score 
--Round the average to 1 decimal place. 
SELECT last_name||' '|| first_name AS students_name,
ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

--Query B5: ). Find the highest, lowest, and average GPA of all students
SELECT MAX(gpa) AS highest_gpa,
MIN(gpa) AS lowest_gpa,
ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
