-- A1: List students whose GPA is 3.5 or higher,
-- ordered from highest GPA to lowest GPA.

SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: List Computer Science courses carrying 4 credits.

SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
