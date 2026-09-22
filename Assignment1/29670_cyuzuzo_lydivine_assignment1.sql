-- A1: List students with a GPA of 3.5 or higher,

SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- A2: List all 4-credit courses in the Computer Science department,
-- showing the course name, course code, and instructor.
SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

-- A3: Classify every student based on GPA using CASE,
-- showing the student's name and academic standing.
SELECT first_name,
       last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students


-- showing their name and enrollment date.
SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
DESC students;
desc enrollments;
-- A4: List students whose email domain is email.com and whose
-- enrollment date is on or after January 1, 2024,
-- showing their name and enrollment date, sorted by enrollment date.
SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= TO_DATE('01-JAN-2024', 'DD-MON-YYYY')
ORDER BY enrollment_date ASC;
-- B1: Calculate the average salary of employees in each department,
-- round the average salary to 2 decimal places,
-- and order departments from highest to lowest average salary.
SELECT d.name AS department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
JOIN employees e
    ON d.department_id = e.department_id
GROUP BY d.name
ORDER BY average_salary DESC;


DESC employees;

-- B1: Calculate the average salary of employees in each department,
SELECT d.name AS department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
JOIN employees e
    ON d.department_id = e.department
GROUP BY d.name
ORDER BY average_salary DESC;

-- B1: Calculate the average salary of employees in each department,

SELECT d.department_name AS department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
JOIN employees e
    ON d.department_id = e.department
GROUP BY d.department_name
ORDER BY average_salary DESC;

desc departments;
desc employees;

-- B1: Show each department and the average salary of its employees,
SELECT d.department_name AS department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
JOIN employees e
    ON d.department_id = e.department
GROUP BY d.department_name
ORDER BY AVG(e.salary) DESC;

SELECT DISTINCT department
FROM employees
ORDER BY department;


-- B1: Show each department and the average salary of its employees,
-- rounded to 2 decimal places and ordered from highest to lowest average salary.
SELECT d.department_name AS department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
JOIN employees e
    ON e.department = TO_CHAR(d.department_id)
GROUP BY d.department_name
ORDER BY AVG(e.salary) DESC;

-- B2: Show each course and the number of students enrolled in it,
-- including courses with zero enrollments, ordered by enrollment count.
SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;


-- B3: List courses that have more than 5 student enrollments,
-- using HAVING to filter the grouped results.
SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.course_id) > 5;


-- B4: Show each student and their average score across enrollments,
-- including only students with at least one non-NULL score.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
GROUP BY s.first_name, s.last_name
HAVING COUNT(e.score) > 0;

-- B5: Find the highest, lowest, and average GPA across all students,
-- displaying each result in its own labeled column.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1: List each enrollment with the student's full name,
-- course name, and grade using INNER JOIN across the three tables.
SELECT s.first_name || ' ' || s.last_name AS student_full_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
    ON s.student_id = e.student_id
INNER JOIN courses c
    ON e.course_id = c.course_id;
    
    
    -- C2: List every course with the budget of the department
-- that offers it, including courses with no matching department.
SELECT c.course_name,
       d.bugdet AS department_budget
FROM courses c
LEFT JOIN departments d
    ON c.department = d.department_name;
    
    DESC courses;
    

-- C2: List every course with the budget of its department,
-- displaying NULL when no matching department budget is found.
SELECT c.course_name,
       NVL(TO_CHAR(d.budget), 'NULL') AS department_budget
FROM courses c
LEFT JOIN departments d
    ON c.department = d.department_name;
    
    
desc employees;

-- C3: List every employee next to their manager's name,
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
    ON e.manager_id = m.employee_id;

 -- C4: List students who have no enrollments,
-- using a LEFT JOIN and displaying NULL for the missing enrollment.
SELECT s.first_name || ' ' || s.last_name AS student_full_name,
       'NULL' AS enrollment
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: List every department with its manager's name
SELECT d.department_name,
       e.first_name || ' ' || e.last_name AS manager_name,
       COUNT(emp.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees e
    ON d.manager_id = e.employee_id
LEFT JOIN employees emp
    ON emp.department = d.department_name
GROUP BY d.department_name,
         e.first_name,
         e.last_name
ORDER BY d.department_name;


-- C4: List all students who have no enrollments,
-- using a LEFT JOIN and filtering for students with no matching enrollment.
SELECT s.first_name || ' ' || s.last_name AS student_full_name
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

desc enrollments;

-- C4: List all students who have no enrollments,
-- using a LEFT JOIN and filtering for students with no matching enrollment.
SELECT s.first_name || ' ' || s.last_name AS student_full_name
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;


SELECT COUNT(DISTINCT student_id) AS students_with_enrollments
FROM enrollments;


-- D1: List the names of students enrolled in PL/SQL Programming,
-- using a subquery to find the course ID for course code CS202.
SELECT first_name,
       last_name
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


-- D2: List courses whose average enrollment score is above

SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e1.score)
    FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
);



-- D3: Find employee(s) with the highest salary in their own department,
-- using a correlated subquery to compare each salary with the department maximum.
SELECT e.first_name,
       e.last_name,
       e.salary,
       e.department
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);



-- D4: List courses that have never had an enrollment,
-- using IN with a subquery to identify courses that have enrollments.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);

-- E1: Add an advisor_id column to STUDENTS and make it
-- a foreign key referencing EMPLOYEES(employee_id).
ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);


-- E2: Increase the salary of every employee in the Engineering
-- department by 5%.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
commit;


-- E3: First, check which enrollments will be affected by the DELETE.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3: Delete enrollments that have Active status, grade C,
-- and a score below 73.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  commit;
  
  
  -- E4: Create a view showing the full name, GPA, and enrollment date
-- of students with a GPA of 3.7 or above, ordered by GPA descending.
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;


--f1 Each distinct enrollment date is treated as a separate cohort.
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