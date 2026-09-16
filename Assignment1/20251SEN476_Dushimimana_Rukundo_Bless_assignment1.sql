-- q1: select first name, last name, and email sorted by GPA descending.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- q2: Retrieves courses in "Computer Science" offering 4 credits, showing course name, code, and instructor.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

-- Q3: Uses CASE to evaluate GPA ranges and categorize student standing as Honors, Good, or Probation.
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE 
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- Q4: Filters students with email domain 'email.com' enrolled on/after Jan 1, 2024, sorted by enrollment date.
SELECT first_name || ' ' || last_name AS student_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com' 
  AND enrollment_date >= TO_DATE('01-JAN-2024', 'DD-MON-YYYY')
ORDER BY enrollment_date ASC;
