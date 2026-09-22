SECTION A: Filtering, Sorting, and Expressions (15 pts)
-- ============================================================
--a1  the questions says List the first name, last name, and email of all students with a GPA of 3.5 or higher,
--ordered from highest to lowest GP
--Here we are using select statement to retrieve data  from  students table and where is used for filtering  the we sort our data using order by
-- in order to get what are asked in this question

SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

--A2 (3 pts). List all courses in the "Computer Science" department that carry 4 credits, showing
--  here there is a use of select statement to retrieve data from table courses an we use where to filter our data in addition with AND
-- where this and operator is used  to retrieve data where two conditions are met which is department = 'Computer Science' and credits = 4
course name, course code, and instructor.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
AND credits = 4;

-- A3 (4 pts). Using CASE, produce a report of every student's name and a new column standing that
--shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything
--below 3.0.

-- first of all we are using select statement to retrieve data from students table  and we use case statement in to evaluate different conditions
-- with involvment of creating a new column called standing which will be invlolving all conditions that are mentioned in the question
-- and we use string concatenation operator to combines two names as one
SELECT first_name || ' ' || last_name AS full_name,
gpa,
CASE
WHEN gpa >= 3.7 THEN 'Honors'
WHEN gpa >= 3.0 THEN 'Good'
ELSE 'Probation'
END AS standing
FROM students;

--A4 (5 pts). List all students whose email domain is email.com and who enrolled on or after 1-
--JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date
--rom STUDENTS, not ENROLLMENTS.)
 -- we use select to retrieve data froms students  and then we use where to filter our data based 
 -- based on email and enrlolment date with invlovement of like '%@email.com' to match the string that end with this domain
 -- and we use order by to sort our data based on enrollment date
 SELECT first_name || ' ' || last_name AS full_name,
enrollment_date
FROM students
WHERE email LIKE '%email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
  
  --Section B: Aggregation and Grouping (20 pts)

-- NAME and Average salary per department, rounded to 2 decimals, highest first.
