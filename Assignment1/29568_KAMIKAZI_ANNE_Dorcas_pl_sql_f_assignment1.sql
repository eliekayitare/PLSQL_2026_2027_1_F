 

SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;  
  
  A3) Use CASE to classify students according to their GPA.

SELECT first_name || ' ' || last_name AS student_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

     A4) Students using email.com who enrolled from 1-Jan-2024
              SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
      
      
      SECTION B (Aggregation and Grouping)
      
 /*B1 Find the average salary in each department*/
SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

 /* B2: This query counts the number of students enrolled
 in each course, including courses with no students.*/

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;



    /* B3: This query displays courses that have more
 than 5 enrollments.*/

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e
ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5;

   /* B4: This query calculates the average score
 for each student who has a recorded score.*/

SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name, s.last_name;
    
    
     /*B5: This query finds the highest, lowest,and average GPA of all students */

SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;



