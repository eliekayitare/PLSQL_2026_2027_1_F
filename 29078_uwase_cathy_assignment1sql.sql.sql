--          SECTION A 
--1)SELECT first_name,
--       last_name,
--       email
--FROM students
--WHERE gpa >= 3.5
--ORDER BY gpa DESC; // this is query  that finds Students with GPA 3.5 or higher

--2) SELECT course_name,
--       course_code,
--       instructor
--FROM courses
--WHERE department = 'Computer Science'
--AND credits = 4; //query showing Computer Science courses with 4 credits

--3) SELECT first_name,last_name,gpa,
--CASE
--WHEN gpa >= 3.7 THEN 'Honors'
--WHEN gpa >= 3.0 AND gpa <= 3.69 THEN 'Good'
--ELSE 'Probation'
--END AS standing
--FROM students; // this query Student standing according to gpa using CASE

--4) SELECT first_name,last_name,enrollment_date
--FROM students
--WHERE email LIKE '%@email.com'
--AND enrollment_date >= TO_DATE('01-JAN-2024', 'DD-MON-YYYY')
--ORDER BY enrollment_date; //Students with email.com domain enrolled on/after 1-Jan-2024

                SECTION B
                
--B1) SELECT department,
--ROUND(AVG(salary), 2) AS average_salary
--FROM employees
--GROUP BY department
--ORDER BY average_salary DESC; //Average salary for each department    

--B2)  SELECT c.course_name,
--       COUNT(e.course_id) AS enrollment_count
--FROM courses c
--LEFT JOIN enrollments e
--       ON c.course_id = e.course_id
--GROUP BY c.course_name
--ORDER BY enrollment_count DESC; //courses with zero enrollments, use a LEFT JOIN from COURSES to ENROLLMENTS

--B3) SELECT c.course_name,
--COUNT(e.course_id) AS enrollment_count
--FROM courses c
--JOIN enrollments e
--ON c.course_id = e.course_id
--GROUP BY c.course_name
--HAVING COUNT(e.course_id) > 5
--ORDER BY enrollment_count DESC;// courses that have more than 5 enrollments

--B4)SELECT
--    s.first_name || ' ' || s.last_name AS full_name,
--    ROUND(AVG(e.score), 1) AS average_score
--FROM students s
--JOIN enrollments e
--    ON e.student_id = s.student_id
--WHERE s.student_id IN (
--    SELECT student_id
--    FROM enrollments
--    WHERE score IS NOT NULL
--)
--GROUP BY s.student_id, s.first_name, s.last_name;//Show each student's name and average score who have at least one enrollment with a non-NULL score

-- B5) SELECT
--    MAX(gpa) AS highest_gpa,
--    MIN(gpa) AS lowest_gpa,
--    ROUND(AVG(gpa), 2) AS average_gpa
--FROM students; //highest, lowest, and average GPA across all students in a single query


                SECTION C
--C1)SELECT
--    s.first_name || ' ' || s.last_name AS full_name,
--    c.course_name,
--    e.grade
--FROM students s
--INNER JOIN enrollments e
--    ON s.student_id = e.student_id
--INNER JOIN courses c
--    ON e.course_id = c.course_id; //student full name, course name, and grade. For all enrollments using an inner join 
    
--C2)SELECT
--    c.course_name,
--    d.budget
--FROM courses c
--LEFT JOIN departments d
--    ON c.department = d.department_name;  //Show each course and its department budget

--C3) SELECT
--    e.first_name || ' ' || e.last_name AS employee_name,
--    CASE
--        WHEN m.employee_id IS NULL THEN 'No Manager'
--        ELSE m.first_name || ' ' || m.last_name
--    END AS manager_name
--FROM employees e
--LEFT JOIN employees m
--    ON e.manager_id = m.employee_id;// Using a self-join on EMPLOYEES, list every employee's name next to their manager name.

--C4)SELECT
--    s.first_name,
--    s.last_name
--FROM students s
--LEFT JOIN enrollments e
--    ON s.student_id = e.student_id
--WHERE e.student_id IS NULL; //For employees with no manager, show 'No Manager' instead of NULL.

--C5) SELECT
--    d.department_name,
--    m.first_name || ' ' || m.last_name AS manager_name,
--    COUNT(e.employee_id) AS employee_count
--FROM departments d
--LEFT JOIN employees m
--    ON d.manager_id = m.employee_id
--LEFT JOIN employees e
--    ON d.department_name = e.department
--GROUP BY
--    d.department_id,
--    d.department_name,
--    m.first_name,
--    m.last_name; //Show each department, its manager, and employee count


                    SECTION D 
 
-- D1) SELECT first_name, last_name
--FROM students
--WHERE student_id IN (
--    SELECT student_id
--    FROM enrollments
--    WHERE course_id = (
--        SELECT course_id
--        FROM courses
--        WHERE course_code = 'CS202'
--    )
--    ); 
--    // Using a subquery, list the names of students who are enrolled in "PL/SQL

--D2)SELECT c.course_name
--FROM courses c
--WHERE (SELECT AVG(e.score)
--FROM enrollments e
--WHERE e.course_id = c.course_id) > (
--SELECT AVG(score)
--FROM enrollments);//Lists courses whose average score is above the overall average score.
    
    
--D3) SELECT e.first_name, e.last_name, e.salary, e.department
--FROM employees e
--WHERE e.salary = (
--    SELECT MAX(e2.salary)
--    FROM employees e2
--    WHERE e2.department = e.department
--); // Finds employees with the highest salary in their department
    
--D4)SELECT course_name
--FROM courses
--WHERE course_code NOT IN (
--    SELECT course_code
--    FROM enrollments
--); // Lists courses with no student enrollments.  
            
      SECTION E
      
--E1) ALTER TABLE students
--ADD advisor_id NUMBER;
--
--ALTER TABLE students
--ADD CONSTRAINT fk_student_advisor
--FOREIGN KEY (advisor_id)
--REFERENCES employees(employee_id); //Adds an advisor ID column to STUDENTS and links it to an employee.

--E2) UPDATE employees
--SET salary = salary * 1.10
--WHERE department = 'Engineering';//Raises the salary of all employees in the Engineering department.   

--E3) SELECT *
--FROM enrollments
--WHERE status = 'Active'
--  AND grade = 'C'
--  AND score < 73;

--DELETE FROM enrollments
--WHERE status = 'Active'
--  AND grade = 'C'
--  AND score < 73;// deleting the row

--E4)CREATE VIEW honor_roll AS
--SELECT first_name || ' ' || last_name AS full_name,
--       gpa,
--       enrollment_date
--FROM students
--WHERE gpa >= 3.7;//Creates an honor-roll view for students with GPA 3.7 or higher.

--SELECT *
--FROM honor_roll
--ORDER BY gpa DESC;//Displays the honor-roll students from highest to lowest GPA.
--              SECTION F 
--F1) SELECT first_name,
--       last_name,
--       gpa,
--       enrollment_date,
--       RANK() OVER (
--           PARTITION BY enrollment_date
--           ORDER BY gpa DESC
--       ) AS gpa_rank
--FROM students;//Ranks students by GPA within each enrollment date cohort.





      