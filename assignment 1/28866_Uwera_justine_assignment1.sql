-- Assignment 1
-- ============================================================
-- SECTION A: Filtering, Sorting, and Expressions
-- ============================================================
-- A1
-- This query selects students whose GPA is at least 3.5 then order by highest to lowest.
SELECT first_name,last_name,email FROM STUDENTS WHERE gpa>=3.5 ORDER BY gpa DESC;
-- A2
--all courses in the "Computer Science" department that carry 4 credits
SELECT course_name, course_code, instructor FROM courses WHERE department='Computer Science' AND credits=4;
--A3
--classifying GPA into 3 standings based on GPA
SELECT  first_name ||' '|| last_name AS student_name,gpa,
             CASE
                    WHEN gpa >= 3.7 THEN 'Honors'
                    WHEN gpa >=3.0 and gpa<= 3.69 THEN 'Good'
                    ELSE 'Probation'
                END AS standing
FROM students;
-- A4
--  students whose email domain is email.com and who enrolled on or after 1-JAN-2024 showing name and enrollment date, sorted by enrollment date
SELECT first_name ||' '|| last_name AS student_name,enrollment_date 
FROM students WHERE email LIKE '%@email.com' AND enrollment_date >= DATE '2024-01-01' ORDER BY  enrollment_date;

--Section B: Aggregation and Grouping
--===========================================
--B1
--department  and the   average salary of its employees order by average salary
SELECT department_name,ROUND(AVG(salary),2) AS average_salary FROM employees GROUP BY department_name ORDER BY average_salary ;
--B2
--course's course name and how many students are enrolled in it including courses with zero enrollment
SELECT c.course_name,COUNT(e.enrollment_id) AS enrollment_count FROM courses c LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name ORDER BY enrollment_count DESC;
--B3
--only the courses that have more than 5 enrollments.
SELECT c.course_name,COUNT(e.enrollment_id) AS enrollment_count FROM courses c INNER JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name HAVING COUNT(e.enrollment_id) > 5;
--B4
--Calculating  average enrollment score per student.
SELECT   s.first_name|| ' ' ||s.last_name AS student_name,ROUND(AVG(e.score), 1) AS average_score FROM students s
INNER JOIN enrollments e ON s.student_id = e.student_id WHERE e.score IS NOT NULL GROUP BY s.student_id, s.first_name, s.last_name;
--B5
-- highest, lowest, and average GPA
SELECT MAX(gpa) AS highest_gpa,MIN(gpa) AS lowest_gpa,AVG(gpa) AS average_gpa FROM students ;
-- SECTION C: JOINS
-- ============================================================
--C1
--Enrollement list full name, grade and course name using INNER JOIN TO connect them
SELECT  s.first_name|| ' ' ||s.last_name AS full_name, e.grade,c.course_name FROM enrollments e
INNER JOIN students s ON e.student_id = s.student_id INNER JOIN courses c ON e.course_id = c.course_id;
--C2
--course together with the department's budget based on departmenr name
SELECT c.course_name,c.department,d.budget FROM courses c LEFT JOIN departments d ON c.department = d.department_name;
--C3
--self-join on EMPLOYEES and  employees where  no manager, showing  'No Manager' instead of NULL
SELECT e.first_name || ' ' || e.last_name AS employee_name, NVL(m.first_name, 'No') || ' ' || NVL(m.last_name, 'Manager') AS manager_name
FROM  employees e LEFT  JOIN employees m ON e.manager_id = m.employee_id;
--C4
--students who have no enrollments at all
SELECT s.student_id,s.first_name || ' ' || s.last_name AS full_name FROM students s LEFT JOIN enrollments e ON s.student_id = e.student_id WHERE e.student_id IS NULL;
--C5
--Every department along with the name of its manager and number of employees
SELECT d.department_name, m.first_name ||' '|| m.last_name AS manager_name, COUNT(e.employee_id) AS employee_count
FROM  DEPARTMENTS d LEFT JOIN EMPLOYEES m ON d.manager_id = m.employee_id LEFT JOIN 
EMPLOYEES e ON d.department_name = e.department_name GROUP BY  d.department_id,d.department_name, m.first_name,m.last_name;
--SECTION D: Subqueries 
-- =============================================================================
-- D1
--List the names of students who are enrolled in "PL/SQL Programming
SELECT first_name || ' ' || last_name AS student_name FROM students WHERE  student_id IN ( SELECT student_id FROM enrollments WHERE 
course_id IN (SELECT course_id FROM  courses  WHERE course_code = 'CS202' OR course_name = 'PL/SQL Programming'));
--D2
--listing every courses performing above overall average enrollement score.
SELECT c.course_id,c.course_code,c.course_name FROM courses c
WHERE ( SELECT AVG(e.score)  FROM enrollments e WHERE e.course_id = c.course_id) > ( SELECT AVG(score) FROM enrollments);
--D3
--The employee(s) with the highest salary in their own department
SELECT e.first_name || ' ' || e.last_name AS employee_name,e.department_name,e.salary FROM employees e
WHERE e.salary = ( SELECT MAX(em.salary)FROM employees em WHERE em.department_name = e.department_name);
--D4
--The names of courses that have never had a single enrollment.
SELECT course_name FROM courses WHERE course_id NOT IN ( SELECT DISTINCT course_id  FROM enrollments  WHERE course_id IS NOT NULL);
-- SECTION E: Data Definition & Manipulation 
-- =============================================================================
-- E1
--New column advisor_id NUMBER to the STUDENTS table, referencing employees(employee_id)
ALTER TABLE students ADD advisor_id NUMBER REFERENCES employees(employee_id);
--E2
--Raising the salary of every employee in the "Engineering" department by 5%.
UPDATE employees SET salary = salary * 1.05 WHERE department = 'Engineering';
--E3
--  SELECT query to confirm target rows  to delete
SELECT * FROM enrollments WHERE status = 'Active'   AND grade = 'C' AND score < 73;
--Deleting  statement targeting exact matching criteria verified above.
DELETE FROM enrollments WHERE status = 'Active'   AND grade = 'C' AND score < 73;
--E4
-- Creating a view 
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa,enrollment_date FROM students WHERE  gpa >= 3.7 ORDER BY gpa DESC; 
-- SELECT statement to query the new view:
SELECT * FROM honor_roll;
--F
--F1
--Cohort GPA ranking using  Window Functions.
SELECT 
    first_name || ' ' || last_name AS student_name,enrollment_date,gpa,
    RANK() OVER (
        PARTITION BY enrollment_date 
        ORDER BY gpa DESC
    ) AS cohort_gpa_rank
FROM students;



