--SECTION A	: Filtering, Sorting, and Expressions
--A1. List the first name, last name, and email of all students with a GPA of 3.5 or higher,
--ordered from highest to lowest GPA.
    SELECT  FIRST_NAME, LAST_NAME, EMAIL FROM students WHERE GPA >= 3.5 ORDER BY GPA DESC;
--A2 List all courses in the "Computer Science" department that carry 4 credits, showing
--course name, course code, and instructor.

	SELECT COURSE_NAME, CREDITS, COURSE_CODE, INSTRUCTOR FROM COURSES WHERE CREDITS = 4 AND DEPARTMENT LIKE 'Computer Science';
	--A3 Using CASE, produce a report of every student's name and a new column standing that
--shows 'Honors' for GPA ? 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything
--below 3.0.
    SELECT FIRST_NAME, LAST_NAME, GPA,
    CASE
        WHEN GPA >= 3.7 THEN 'Honors'
        WHEN GPA >= 3.0 AND GPA < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS STANDING
FROM STUDENTS
ORDER BY GPA DESC;
--A4. List all students whose email domain is email.com and who enrolled on or after 1-
--JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date
--from STUDENTS, not ENROLLMENTS.)
	SELECT FIRST_NAME,LAST_NAME,ENROLLMENT_DATE FROM STUDENTS WHERE EMAIL LIKE '%@email.com' AND ENROLLMENT_DATE >= DATE '2024-01-01'ORDER BY ENROLLMENT_DATE;
    
    --
    
   -- Section B: Aggregation and Grouping
--B1. For each department, show the department name and the average salary of its
--employees, rounded to 2 decimal places. Order by average salary descending.

SELECT d.department_name, ROUND(AVG(e.salary), 2) AS avg_salary FROM departments d JOIN employees e ON e.department = d.department_name GROUP BY d.department_name ORDER BY avg_salary DESC;
--B2  Show each course's course name and how many students are enrolled in it (count of
--rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by
--enrollment count descending
SELECT c.course_name,COUNT(e.enrollment_id) AS enrollment_count FROM COURSES c LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_name ORDER BY enrollment_count DESC;

--B3 .. Using HAVING, list only the courses that have more than 5 enrollments
SELECT c.course_name,COUNT(e.enrollment_id) AS enrollment_count FROM COURSES c JOIN enrollments e ON e.course_id = c.course_id GROUP BY c.course_name  HAVING COUNT(e.enrollment_id) > 5 ORDER BY enrollment_count DESC;

--B4. For each student, show their full name and their average score across all their
--enrollments, but only include students who have at least one enrollment with a non-NULL score.
--Round the average to 1 decimal place.

SELECT s.first_name, s.last_name,ROUND(AVG(e.score), 1) AS avg_score FROM STUDENTS s JOIN enrollments e ON e.student_id = s.student_id GROUP BY s.first_name, s.last_name HAVING COUNT(e.score) > 0 ORDER BY avg_score DESC;

--B5 (4 pts). Find the highest, lowest, and average GPA across all students in a single query, each
--in its own labeled column.
SELECT MAX(gpa) AS highest_gpa,MIN(gpa) AS lowest_gpa,ROUND(AVG(gpa), 2) AS average_gpa FROM STUDENTS;

--Section C: Joins
--C1. List each enrollment as: student full name, course name, and grade. For all enrollments,
--using an inner join across the three relevant tables.
SELECT s.first_name || ' ' || s.last_name AS student_name,e.grade FROM ENROLLMENTS e JOIN students s ON s.student_id = e.student_id JOIN courses c ON c.course_id = e.course_id; 

--C2 . List every course together with the department's budget for the department that offers
--it (match on courses.department to departments.department_name). Include courses even if no
--matching department budget is found.
SELECT c.course_name, d.budget FROM courses c LEFT JOIN DEPARTMENTS d ON d.department_name = c.department ORDER BY c.course_name;


--C3. Using a self-join on EMPLOYEES, list every employee's name next to their manager's
--name. For employees with no manager, show 'No Manager' instead of NULL.
SELECT e.first_name || ' ' || e.last_name AS employee_name, NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name FROM EMPLOYEES e LEFT JOIN EMPLOYEES m ON e.manager_id = m.employee_id ORDER BY employee_name;

--C4. List all students who have no enrollments at all (use a JOIN and filter for the missing
--side; do not use a subquery here).
SELECT s.first_name,s.last_name FROM students s LEFT JOIN enrollments e ON e.student_id = s.student_id WHERE e.student_id IS NULL;

--C5. List every department along with the name of its manager (join
--DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in
--that department (from EMPLOYEES.department matching by name). One row per department.
SELECT d.department_name,NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,NVL(emp_count.employee_count, 0) AS employee_count
FROM DEPARTMENTS d LEFT JOIN employees m ON d.manager_id = m.employee_id LEFT JOIN (SELECT department, COUNT(*) AS employee_count
FROM employees GROUP BY department) emp_count  ON emp_count.department = d.department_name ORDER BY d.department_name;

--Section D: Subqueries

--D1. Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL
--Programming" (course code CS202).
SELECT first_name,last_name FROM students WHERE student_id IN (SELECT e.student_id FROM ENROLLMENTS e WHERE e.course_id = (SELECT course_id  FROM courses WHERE course_code = 'CS202'));

--D2. Using a correlated subquery, list every course whose average enrollment score is above
--the overall average score across all enrollments.

SELECT c.course_name FROM COURSES c WHERE (SELECT AVG(e.score) FROM enrollments e WHERE e.course_id = c.course_id) > (SELECT AVG(score)
FROM enrollments);

--D3. Find the employee(s) with the highest salary in their own department, using a correlated
--subquery (i.e., the employee's salary equals the max salary among employees in the same
--department).
SELECT e.first_name,e.last_name,e.department,e.salary FROM EMPLOYEES e WHERE e.salary = (SELECT MAX(e2.salary) FROM employees e2
WHERE e2.department = e.department) ORDER BY e.department;

--D4. Using IN with a subquery, list the names of courses that have never had a single
--enrollment.
SELECT course_name FROM COURSES WHERE course_id NOT IN (SELECT course_id FROM ENROLLMENTS WHERE course_id IS NOT NULL);

--Section E: Data Definition & Manipulation

--E1. Add a new column advisor_id NUMBER to the STUDENTS table, referencing
--employees(employee_id). Write the ALTER TABLE statement (do not just describe it).
ALTER TABLE STUDENTS ADD advisor_id NUMBER REFERENCES employees(employee_id);


--E2 . Write an UPDATE statement that raises the salary of every employee in the
--"Engineering" department by 5%.
UPDATE employees SET salary = salary * 1.05 WHERE department = 'Engineering';

--E3. Write a DELETE statement that removes all enrollments with status = 'Active' and a
--grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you
--used to confirm which rows would be affected (include both in your submission).
SELECT * FROM ENROLLMENTS WHERE status = 'Active' AND grade = 'C' AND score < 73;

--E4. Create a view called honor_roll that shows the full name, GPA, and enrollment date of
--every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single
--SELECT * FROM honor_roll query that would be used to check it.
CREATE VIEW honor_roll AS SELECT first_name || ' ' || last_name AS full_name,gpa,enrollment_date FROM STUDENTS WHERE gpa >= 3.7 ORDER BY GPA DESC;

--Section F: Bonus
--F1. Using a window function (RANK() or DENSE_RANK()), rank students by GPA
--within their own enrollment cohort (group by enrollment_date, treating each distinct date as a
--cohort). Show student name, enrollment date, GPA, and rank.

SELECT first_name || ' ' || last_name AS student_name,enrollment_date,gpa, RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank FROM STUDENTS ORDER BY enrollment_date, gpa_rank;



