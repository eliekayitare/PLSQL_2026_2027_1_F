--SECTION A

--A1. Listing the first name, last name, and email of all students with a GPA of 3.5 or higher, 
--ordered from highest to lowest GPA.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;