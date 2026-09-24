-- A1: Display the first name, last name, and email of students
-- whose GPA is 3.5 or higher, ordered from highest GPA to lowest.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-- A2: Display Computer Science courses that carry 4 credits, showing the course name, course code, and instructor.
SELECT course_name,course_code,instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
-- A3: Use a CASE expression to classify every student according to their GPA as Honors, Good, or Probation.
SELECT first_name || ' ' || last_name AS student_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;
-- A4: Display students whose email domain is email.com and whose enrollment date is on or after January 1, 2024.The enrollment_date is taken from the STUDENTS table.
SELECT first_name || ' ' || last_name AS student_name,enrollment_date
FROM students
WHERE LOWER(email) LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
-- B1: Calculate the average salary for employees in each department.
-- The average salary is rounded to two decimal places and departments are ordered from the highest average salary to the lowest.
SELECT department, ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;
-- B2: Display every course and the number of students enrolled in the course
--  A LEFT JOIN is used so that courses with zero enrollments are also included.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
--Using HAVING, list only the courses that have more than 5 enrollments. 
SELECT c.course_name,COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;
-- B4: Calculate each student's average enrollment score.
-- Only students with at least one non-NULL score are included.The average score is rounded to one decimal place.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY student_name;
-- B5 Find the highest, lowest, and average GPA across all students in a single query, each in its own labeled column
SELECT MAX(gpa) AS highest_gpa,
 MIN(gpa) AS lowest_gpa, ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
-- section c
--C1 Display every enrollment with the student's full name,course name, and grade. 
--INNER JOINs connect students to their enrollments and enrollments to their courses.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
        ON s.student_id = e.student_id
INNER JOIN courses c
        ON e.course_id = c.course_id;
-- C2: Display every course together with the budget of its department. A LEFT JOIN ensures that courses are included even when no matching department is found
SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
       ON c.department = d.department_name;     
-- C3: Use a self-join on EMPLOYEES to display each employee next to their manager. Employees without a manager are shown as 'No Manager'.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
       ON e.manager_id = m.employee_id;
-- C4: Find students who have no enrollments.
-- A LEFT JOIN keeps every student, while the WHERE condition
-- identifies students for whom no enrollment row exists.

SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
       ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;      
-- C5: Display every department, its manager's name, and the number of employees belonging to that department.
-- The department-to-manager relationship uses manager_id,
-- while employee counts are matched using department names.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
       ON d.manager_id = m.employee_id
LEFT JOIN employees e
       ON d.department_name = e.department
GROUP BY d.department_name,
         m.first_name,
         m.last_name
ORDER BY d.department_name;

-- D1. Display students enrolled in PL/SQL Programming (CS202) using a subquery.
SELECT first_name,
       last_name,
       email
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
-- D2. Display courses whose average enrollment score is above the overall average score.
SELECT c.course_name,
       ROUND(AVG(e.score), 2) AS average_score
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING AVG(e.score) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
    WHERE e2.course_id = c.course_id
);
-- D3. Display employees who have the highest salary within their department.
SELECT e.first_name,
       e.last_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);
-- D4. Display courses that have never been enrolled in by any student.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);
-- E1. Add advisor_id to STUDENTS and create a foreign key referencing EMPLOYEES.
ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);
-- E2. Increase the salary of every employee in the Engineering department by 5%.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
COMMIT;
-- E3. Preview the enrollments that will be deleted.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7;
SELECT *
FROM honor_roll
ORDER BY gpa DESC;
-- F1. Rank students by GPA within each enrollment-date cohort.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date,
         gpa_rank;