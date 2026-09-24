--A1 this query will Display the first name, last name, and email -- of students whose GPA is 3.5 or higher. -- ORDER BY GPA DESC sorts students from highest -- GPA to lowest GPA.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
--A2 This query shall Display the course name, course code, and instructor -- for 4-credit courses offered by the Computer Science department. -- WHERE filters courses by department and credit value.
 SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
AND credits = 4;
--A3 This query will display each student's first name, last name and standing based on their GPA. 
SELECT first_name, last_name, gpa,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;
--A4 This query displays the names and email  based on the enrollment dates.
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
--B1 This query will show the department name and the average salary of its employees, rounded to 2 decimal places Order by average salary descending.
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;
--B2 Enrollment count per course, including courses with 0 enrollments
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;
--B3 Enrollment count per course, including courses with 0 enrollments
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;
--B4 This query will Average score per student (only students with a non-NULL score)
SELECT s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
GROUP BY s.first_name || ' ' || s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;
--B5 This query will display the  Highest, lowest, and average GPA across all students
SELECT MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
--C1 This query Student, course, and grade for every enrollment (inner join, 3 tables)
SELECT s.first_name || ' ' || s.last_name AS full_name,
    c.course_name,
    e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;
Course with its department's budget (LEFT JOIN)
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;
--C2 This query shows Course with its department's budget (LEFT JOIN)
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;
--C3 This query Self-joins on employees: employee next to manager's name
SELECT e.first_name || ' ' || e.last_name AS employee_name,
    CASE WHEN m.employee_id IS NULL THEN 'No Manager'
         ELSE m.first_name || ' ' || m.last_name
    END AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id
ORDER BY employee_name;
--C4 This query shows Students with no enrollments at all (JOIN, not subquery)
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;
--C5 This Query shows Department with manager name and employee count (one row each)
SELECT d.department_name,
    m.first_name || ' ' || m.last_name AS manager_name,
    (SELECT COUNT(*) FROM employees e WHERE e.department = d.department_name) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id;
--D1 This query shows Students enrolled in PL/SQL Programming (CS202), subquery only
SELECT first_name, last_name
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
--D2 This query shows Courses whose average score is above the overall average (correlated subquery)
SELECT c.course_name,
    (SELECT ROUND(AVG(e.score), 2)
     FROM enrollments e
     WHERE e.course_id = c.course_id) AS course_avg_score
FROM courses c
WHERE (SELECT AVG(e.score)
       FROM enrollments e
       WHERE e.course_id = c.course_id)
      > (SELECT AVG(score) FROM enrollments)
ORDER BY course_avg_score DESC;
--D3 This query shows . Employee(s) with the highest salary in their own department (correlated subquery)
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
)
ORDER BY e.department;
--D4 This query Courses that have never had a single enrollment (IN with subquery)
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);
--E1 This query . Add advisor_id column to STUDENTS, referencing employees(employee_id)
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);
--E2 This query raises salary  by 5% for all employees in Engineering
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
--E3 This query Run the SELECT first and check the rows before running the DELETE. 
SELECT enrollment_id, student_id, course_id, grade, score, status
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;
DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;
--E4 This query Creates honor_roll view (GPA >= 3.7) and query it
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
SELECT * FROM honor_roll;
--F1 This query ranks students by GPA within their enrollment_date cohort
SELECT first_name || ' ' || last_name AS full_name,
    enrollment_date,
    gpa,
    RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
--F1 This query ranks students by GPA within their enrollment_date cohort
SELECT first_name || ' ' || last_name AS full_name,
    enrollment_date,
    gpa,
    RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;


