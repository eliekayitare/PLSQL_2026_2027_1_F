--SECTION A

--A1. Listing the first name, last name, and email of all students with a GPA of 3.5 or higher, 
--ordered from highest to lowest GPA.

SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

--A2 Listing all courses in the "Computer Science" department that carry 4 credits, showing 
--course name, course code, and instructor.

SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

--A3 Using CASE ti oridyce a reoirt if evert stydent name and showing different categories

SELECT first_name, last_name, gpa,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;

--A4 Listing students with email.com who enrolled after January 1, 2024.alter

SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

--SECTION B

--B1 average salary by department
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

--B2 students that need left joing so that courses with 0 enrollments show instead of being dropped.alter

SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;

--B3  Using HAVING, list only the courses that have more than 5 enrollments. 

SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

--B4. For each student, show their full name and their average score across all their 
--enrollments, but only include students who have at least one enrollment with a non-NULL score. 
--Round the average to 1 decimal place

SELECT s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
GROUP BY s.first_name || ' ' || s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;

--B5 lowest and highest GPA across all students in a single query, each in its own labeled column.

SELECT MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- SECTION C
