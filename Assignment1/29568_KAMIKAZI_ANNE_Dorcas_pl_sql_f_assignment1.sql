 
SECTION A.
 A1)Display students with GPA OF 3.5 or higher 
     SELECT first_name,last_name,email from students 
 where GPA>=3.5 
 ORDER BY gpa DESC;

A2)Display computer science courses that have 4 credits 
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



     SECTION C(JOINS)
     
     /* C1: This query joins students, enrollments and courses
 to display each student's course and grade.*/

SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s
ON e.student_id = s.student_id
JOIN courses c
ON e.course_id = c.course_id;

   /* C2: This query displays every course together with the budget of the department offering the course.*/

SELECT c.course_name,
       d.budget AS department_budget
FROM courses c
LEFT JOIN departments d
ON c.department = d.department_name;


 /*C3: This query uses a self-join to show each employee together with their manager*/

SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
ON e.manager_id = m.employee_id;


 /*C4: This query finds students who do not have any enrollment records.*/

SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
ON s.student_id = e.student_id
WHERE e.student_id IS NULL;


 /*C5: This query displays each department, its manager and the number of employees working in that department*/

SELECT d.department_name,
       NVL(e.first_name || ' ' || e.last_name, 'No Manager') AS manager_name,
       COUNT(emp.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees e
ON d.manager_id = e.employee_id
LEFT JOIN employees emp
ON d.department_name = emp.department
GROUP BY d.department_name,
         e.first_name,
         e.last_name;



 SECTION D: SUBQUERIES


/* D1: This query uses a subquery to find students who are enrolled in PL/SQL Programming.*/

SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN
(
    SELECT student_id
    FROM enrollments
    WHERE course_id =
    (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
);


/* D2: This query uses a correlated subquery to find courses whose average score is above the overall average.*/

SELECT c.course_name
FROM courses c
WHERE
(
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
)
>
(
    SELECT AVG(score)
    FROM enrollments
);


 /*D3: This query finds employees who have the highest salary within their own department.*/

SELECT first_name || ' ' || last_name AS employee_name,
       department,
       salary
FROM employees e
WHERE salary =
(
    SELECT MAX(salary)
    FROM employees
    WHERE department = e.department
);


 /*D4: This query finds courses that have never had any enrollment.*/

SELECT course_name
FROM courses
WHERE course_id NOT IN
(
    SELECT course_id
    FROM enrollments
);



 SECTION E: DATA DEFINITION AND MANIPULATION


/* E1: This statement adds an advisor_id column to the students table.*/

ALTER TABLE students
ADD advisor_id NUMBER;


/* E1: This statement creates a foreign key so that advisor_id refers to an employee.*/

ALTER TABLE students
ADD CONSTRAINT fk_student_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);


/*E2: This query increases the salary of Engineering
 employees by 5 percent.*/

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

COMMIT;


  /* E3: This SELECT is used first to check the records that will be deleted.*/

SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;


 /* E3: This DELETE removes the records that match the conditions above.*/

DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

COMMIT;


 /*E4: This statement creates the honor_roll view It shows students with a GPA of 3.7 or higher.*/

CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;


 /*E4: This query is used to check the honor_roll view.*/

SELECT *
FROM honor_roll;



 SECTION F: BONUS


/* F1: This query uses RANK() to rank students by GPA
 within each enrollment-date group.*/

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS student_rank
FROM students
ORDER BY enrollment_date, student_rank;


