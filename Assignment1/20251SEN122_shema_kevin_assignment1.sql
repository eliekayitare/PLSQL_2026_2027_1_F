----<SECTION A>---
----<Q1: 25 ROWS WERE SELECTED FOR STUDENTS ABOVE OR EQUAL 3.5 GPA>----

SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-----<Q2: 5 ROWS WERE RETURNED FOR COURSES IN THE COMPUTER SCIENCE DEPARTMENT WITH 4 CREDITS> -----

SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

-----<Q3 ALL 50 STUDENTS WERE SELECTED WHERE THOSE WITH GPAs GREATER THAN 3.7 STANDING = HONORS> ----
-----<AND GOOD FOR THOSE WITH GPA EQUAL OR ABOVE 3.0 AND PROBATION FOR THE REST>---

SELECT
    first_name,
    last_name,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;

-----<Q4 25 ROW WERE RETURNED FOR STUDENNTS WITH @EMAIL.COM DOMAIN AND WHO ENROLLED AFTER 01-JAN-2024>-----

SELECT
    first_name,
    last_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= TO_DATE('01-JAN-2024', 'DD-MON-YYYY')
ORDER BY enrollment_date;

