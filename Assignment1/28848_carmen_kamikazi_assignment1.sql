--Section A: Filtering, Sorting, and Expressions
-- A1: List first name, last name, email of students with GPA >= 3.5, sorted highest GPA first
SELECT first_name, last_name, email 
FROM students 
WHERE gpa >= 3.5 ORDER BY gpa DESC;

-- A2: List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits= 4;

--A3: Using CASE, produce a report of every student's name and a new column standing that shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0.
SELECT first_name, last_name,
CASE
WHEN gpa >= 3.7 THEN 'Honors'
WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
ELSE 'Probation'
END AS standing
FROM students;

--A4: List all students whose email domain is email.com and who enrolled on or after 1-JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date from STUDENTS, not ENROLLMENTS.
SELECT first_name, last_name, enrollment_date
FROM students               
WHERE email LIKE '%@email.com' AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

--Section B: Aggregation and Grouping
--B1: For each department, show the department name and the average salary of its employees, rounded to 2 decimal places. Order by average salary descending 
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

--B2:Show each course's course name and how many students are enrolled in it (count of rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by enrollment count descending.
SELECT c.course_name, COUNT(e.student_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;

--B3: Using HAVING, list only the courses that have more than 5 enrollments.
SELECT c.course_name, COUNT(e.student_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.student_id) > 5;

--B4: For each student, show their full name and their average score across all their enrollments, but only include students who have at least one enrollment with a non-NULL score. Round the average to 1 decimal place.
SELECT s.first_name || ' ' || s.last_name AS full_name, ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name, s.last_name
ORDER BY full_name;

--B5:  Find the highest, lowest, and average GPA across all students in a single query, each in its own labeled column.
SELECT MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa, ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

--Section C: Joins
--C1: List each enrollment as: student full name, course name, and grade. For all enrollments, using an inner join across the three relevant tables
SELECT s.first_name || ' ' || s.last_name AS full_name, c.course_name, e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;

--C2: List every course together with the department's budget for the department that offers it (match on courses.department to departments.department_name). Include courses even if no matching department budget is found.
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

--C3:  Using a self-join on EMPLOYEES, list every employee's name next to their manager's name. For employees with no manager, show 'No Manager' instead of NULL.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

--C4: List all students who have no enrollments at all (use a JOIN and filter for the missing side; do not use a subquery here).
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

--C5: List every department along with the name of its manager (join DEPARTMENTS.manager_id to EMPLOYEES.employee_id), and the number of employees in that department (from EMPLOYEES.department matching by name). One row per department.
SELECT d.department_name, 
COALESCE(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, m.first_name, m.last_name
ORDER BY d.department_name;

--Section D: Subqueries
--D1:  Using a subquery (not a join), list the names of students who are enrolled in "PL/SQL Programming" (course code CS202).
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
WHERE s.student_id IN (
    SELECT e.student_id
    FROM enrollments e
    JOIN courses c ON e.course_id = c.course_id
    WHERE c.course_code = 'CS202'
);

--D2: Using a correlated subquery, list every course whose average enrollment score is above the overall average score across all enrollments.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);

--D3: Find the employee(s) with the highest salary in their own department, using a correlated subquery (i.e., the employee's salary equals the max salary among employees in the same department).
SELECT e.first_name || ' ' || e.last_name AS employee_name, e.salary, e.department
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);

--D4: Using IN with a subquery, list the names of courses that have never had a single enrollment.
SELECT c.course_name
FROM courses c
WHERE c.course_id NOT IN (
    SELECT e.course_id
    FROM enrollments e
);

--Section E: Data Definition & Manipulation
--E1: Add a new column advisor_id NUMBER to the STUDENTS table, referencing employees(employee_id). Write the ALTER TABLE statement (do not just describe it).
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);

--E2:Write an UPDATE statement that raises the salary of every employee in the "Engineering" department by 5%.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

--E3: Write a DELETE statement that removes all enrollments with status = 'Active' and a grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you used to confirm which rows would be affected (include both in your submission).
SELECT *
FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;
DELETE FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

--E4: Create a view called honor_roll that shows the full name, GPA, and enrollment date of every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single SELECT * FROM honor_roll query that would be used to check it.
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
SELECT * FROM honor_roll;

--Section F: Bonus 
--F1: Using a window function (RANK() or DENSE_RANK()), rank students by GPA within their own enrollment cohort (group by enrollment_date, treating each distinct date as a cohort). Show student name, enrollment date, GPA, and rank.
SELECT first_name || ' ' || last_name AS student_name, enrollment_date, gpa, RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS rank
FROM students
ORDER BY enrollment_date, rank;