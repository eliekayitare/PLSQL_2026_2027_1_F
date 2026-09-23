        ----SECTION A: Filtering, Sorting, and Expressions 

-- A1. List first/last name and email of students with GPA >= 3.5.
--     WHERE filters rows by GPA, ORDER BY gpa DESC sorts from highest to lowest.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2. Courses from the Computer Science department that have 4 credits.
--I applied both conditions in the WHERE clause with AND, then sorted
--by course codr so the list is easy to read.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4
ORDER BY course_code;

--A3 Give each student a standing based on GPA: Honors / Good / Probation.
SELECT first_name || ' ' || last_name AS student_name,
       CASE
         WHEN gpa >= 3.7 THEN 'Honors'
         WHEN gpa >= 3.0 THEN 'Good'
         ELSE 'Probation'
       END AS standing
FROM students;

--A4: Students with an @email.com email who enrolled on or after 01-JAN-2024.
SELECT first_name || ' ' || last_name AS student_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


          ----SECTION B: Aggregation and Grouping 

--B1: Average salary of employees per department, rounded to 2 decimals, highest first.
SELECT department AS department_name,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;


--B2: Number of students enrolled in each course, including courses with zero enrollments.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;


--B3: Courses with more than 5 enrollments, using HAVING.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;


--B4: Each student's average score across enrollments that have a score, rounded to 1 decimal.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY full_name;


--B5: Highest, lowest and average GPA across all students.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


                      ----SECTION C:  Joins 

--C1: Every enrollment with student full name, course name and grade, joined across 3 tables.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;


--C2: Every course with the budget of the department offering it; LEFT JOIN keeps courses even if no dept matches.
SELECT c.course_name,
       d.budget AS department_budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;


--C3: Each employee next to their manager's name, using a self-join on EMPLOYEES.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;


--C4: Students with no enrollments at all, found with a JOIN (not a subquery).
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;


--C5: Each department with its manager's name and the number of employees in it.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, m.first_name, m.last_name
ORDER BY d.department_name;


              ----<SECTION D: Subqueries

--D1: Students enrolled in PL/SQL Programming (CS202), found with a subquery, not a join.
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


--D2: Courses whose own average score is above the overall average score, using a correlated subquery.
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score)
       FROM enrollments e
       WHERE e.course_id = c.course_id) > (SELECT AVG(score) FROM enrollments);


--D3: Employees with the highest salary within their own department, via a correlated subquery.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.salary,
       e.department AS department_name
FROM employees e
WHERE e.salary = (SELECT MAX(e2.salary)
                  FROM employees e2
                  WHERE e2.department = e.department);


--D4: Courses that have never been enrolled in (their id never appears in enrollments).
SELECT course_name
FROM courses
WHERE course_id NOT IN (SELECT course_id FROM enrollments);
       

                    ----<SECTION E: Data Definition & Manipulation

--E1: Add a column to the students table. It stores the id of the employee
--    who advises the student, linked to the employees table.
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);


--E2: Give every Engineering employee a 5% raise.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';


--E3: First, check which enrollments will be affected.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

--E3: Now delete them.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
  
  
--E4: Make a view that keeps only top students (GPA of 3.7 or higher).
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

--E4: Show what is inside the view.
SELECT * FROM honor_roll;
 
                         ----<SECTION F: BONUS

--F1: Rank students by GPA. Each different enrollment date is its own group,
--    and the best GPA in each group gets rank 1.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;


