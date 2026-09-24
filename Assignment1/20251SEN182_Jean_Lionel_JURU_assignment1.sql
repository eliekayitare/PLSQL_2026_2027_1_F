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