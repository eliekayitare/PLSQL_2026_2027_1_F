-- A1: Select students whose GPA is 3.5 or higher.
-- ORDER BY sorts the students from the highest GPA to the lowest GPA.
SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
-- A2: Select 4-credit courses offered by the Computer Science department.
-- The WHERE clause filters by department and credit hours.
SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
  -- A3: Classify every student according to their GPA.
-- CASE checks the GPA and assigns the appropriate academic standing.
SELECT first_name,
       last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;
-- A4: Find students whose email address uses the email.com domain
-- and whose enrollment date is on or after January 1, 2024.
-- The enrollment_date comes from the STUDENTS table.
SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1: Calculate the average salary of employees in each department.
-- AVG() calculates the average salary, ROUND() limits it to 2 decimal places,
-- and GROUP BY creates one result for each department.

SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

-- B2: Count the number of enrollment records for each course.
-- A LEFT JOIN ensures that courses with no enrollments are also displayed.
-- COUNT(e.course_id) counts only matching enrollment rows.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
       ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: List courses that have more than 5 enrollment records.
-- GROUP BY creates one group for each course, while HAVING filters
-- the grouped results based on the enrollment count.

SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
     ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.course_id) > 5
ORDER BY enrollment_count DESC;

-- B4: Calculate each student's average enrollment score.
-- The INNER JOIN excludes students with no enrollments.
-- AVG(score) automatically ignores NULL scores.
-- GROUP BY creates one result for each student.

SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
     ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0
ORDER BY full_name;

-- B5: Find the highest, lowest, and average GPA among all students.
-- MAX() returns the highest GPA, MIN() returns the lowest GPA,
-- and AVG() calculates the overall average GPA.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1: Display each enrollment with the student's full name,
-- the course name, and the student's grade.
-- INNER JOIN connects STUDENTS, ENROLLMENTS, and COURSES
-- using their related IDs.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
        ON s.student_id = e.student_id
INNER JOIN courses c
        ON e.course_id = c.course_id;

        -- C2: Display every course together with the budget of its department.
-- LEFT JOIN ensures that courses are included even when no matching
-- department is found in the DEPARTMENTS table.
SELECT c.course_name,
       c.course_code,
       c.department,
       d.budget AS department_budget
FROM courses c
LEFT JOIN departments d
       ON c.department = d.department_name;

-- C3: Display every employee together with their manager.
-- EMPLOYEES is joined to itself because both the employee and manager
-- are stored in the same table.
-- LEFT JOIN keeps employees who do not have a manager.
-- NVL replaces a NULL manager name with 'No Manager'.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
       ON e.manager_id = m.employee_id;
       -- C4: Find students who have no enrollment records.
-- LEFT JOIN keeps every student, including students without enrollments.
-- The WHERE condition identifies students for whom no enrollment was found.
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
       ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: Display each department, its manager, and the number of employees
-- working in that department.
-- The first LEFT JOIN finds the department manager.
-- The second LEFT JOIN counts employees whose department name matches
-- the department name in DEPARTMENTS.
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
       ON d.manager_id = m.employee_id
LEFT JOIN employees e
       ON d.department_name = e.department
GROUP BY d.department_id,
         d.department_name,
         m.first_name,
         m.last_name
ORDER BY d.department_name;

-- D1: Find the students who are enrolled in PL/SQL Programming.
-- The subquery first finds the course_id for course code CS202.
-- The outer query then finds students whose IDs appear in ENROLLMENTS
-- for that course.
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
-- D2: Find courses whose average enrollment score is higher than
-- the overall average score across all enrollments.
-- The subquery calculates the average score for the current course
-- and compares it with the overall average score.
SELECT c.course_name,
       c.course_code
FROM courses c
WHERE (
    SELECT AVG(e1.score)
    FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
);

-- D3: Find employees who have the highest salary within their department.
-- The correlated subquery finds the maximum salary for the current
-- employee's department, then the outer query selects employees
-- whose salary matches that maximum.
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
-- D4: Find courses that have never had an enrollment.
-- The subquery returns the course IDs that appear in ENROLLMENTS.
-- The outer query uses NOT IN to find courses whose IDs are absent
-- from those enrollment records.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);
