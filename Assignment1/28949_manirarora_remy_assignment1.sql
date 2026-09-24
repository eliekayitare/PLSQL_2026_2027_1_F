--A1 asks to list firstname and lastnme of dtudents with GPA of 3.5 or higher with order desc
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

--A2 TO LIST ALL COURSES IN COMPUTER SCIENCE DEPARTMENT WITH 4 CREDITRS SHOWING COURSENAME CODE AND INSTRUCTOR
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
--A3 BY USING CASE TO PRODUCE A REPORT OF EVERY STUDENT NAME ANS NEW COLUMN WITH SOME DETAILS 
SELECT first_name, last_name,
       CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
       END AS standing
FROM students;

--A4 LIST ALL EMAILS DOMAIN IS email.com WHO ENROLLED ON OR AFTER JAN2024WITH SHOWING SOME DETAILS 
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


--SECTION B 

--B1 SHOWING AVERAGE SALARY ROUNDED TO 2 DECIMAL PLACES ORDER BY DESCENDING SHOWING DEPARTMENT NAME 
SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

--B2 BY USING COUNT  TO SHOW SOME DETAILS 
SELECT c.course_name,
       COUNT(e.student_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;

--B3 USING HAVING LIST ONLY COURSES THAT HAVE MORE THAN 5 ENROLLMENTS
SELECT c.course_name,
       COUNT(e.student_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.student_id) > 5
ORDER BY enrollment_count DESC;

--B4 STUDENTS WITH ATLEAST 1 ENROLLMENTS WITH NO NULL SCORE AND ROUND 1 DECIMAL PLACE WITH SHOWING SOME DETAILS 
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name, s.last_name
ORDER BY average_score DESC;

--B5  FIND HIGHEST ,LOWEST AND AVG GPA ACROSS ALL STUDENTS
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


--SECTION C 
 --C1  TO LIST ENROLLMENT  USING INNER JOIN
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
        ON s.student_id = e.student_id
INNER JOIN courses c
        ON e.course_id = c.course_id;
        
--C2 LIST EVERY COURSE TOGETHER WITH ITS DEPARTMNET BUDGET
SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
       ON c.department = d.department_name;
       
--C3  USING SELF JOIN DIPLAY SOME DETAILS
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
           WHEN m.employee_id IS NULL THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM employees e
LEFT JOIN employees m
       ON e.manager_id = m.employee_id;

--C4 LIST ALL STUDENTS WHO HAVE ENROLLMENT USING JOIN 
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
       ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

--C5 LIST EVERY DEPARTMENT ALLONG WITH NAME OF MANAGER AND OTHER DETAILS 

SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
       ON d.manager_id = m.employee_id
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_name, m.first_name, m.last_name;


--SECTION D 

-- D1: List students enrolled in PL/SQL Programming (CS202) , subquery finds the course ID, then another subquery finds the students enrolled in that course.

SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id = (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
);

--D2:CORRELATED SUBQUERY 
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
    WHERE score IS NOT NULL
);

--D3: HIGHEST PAID EMPLOYEE IN EACH DEPARTMENT 
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);

--D4: COURSES WITH NO ENROLLMENT 
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);

--SECTION E

--E1: Add advisor_id to the STUDENTS table
ALTER TABLE students
ADD advisor_id NUMBER;

--CREATING FOREIGN KEY  FOR ADVISOR_ID REFERENCE EMPLOYEE
ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);

--E2:INCREASING ENGINEERING SALARIES 
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

--E3 WRITE DELETE STATEMENT FOR ENROLLMENT ITH STATUS ACTIVE 
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  
  --E4: CREATING A VIEW 
 CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

--E4(B)SHOWING THE VIEW 

SELECT * FROM honor_roll;


--F1: RANKING STUDENTS BY GPA 

-- F1: Rank students by GPA within each enrollment-date cohort.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students;