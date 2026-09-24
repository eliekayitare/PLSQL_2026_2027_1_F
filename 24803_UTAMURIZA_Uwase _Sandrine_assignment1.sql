--section A

-- A1: Students with GPA >= 3.5, best GPA first

SELECT first_name, last_name, email
FROM   students
WHERE  gpa >= 3.5
ORDER  BY gpa DESC;

-- A2: 4-credit Computer Science courses

SELECT course_name, course_code, instructor
FROM   courses
WHERE  department = 'Computer Science'
AND    credits = 4;

-- A3: CASE expression to classify each student's standing

SELECT first_name || ' ' || last_name AS student_name,
       CASE
         WHEN gpa >= 3.7 THEN 'Honors'
         WHEN gpa >= 3.0 THEN 'Good'      
         ELSE 'Probation'                 
       END AS standing
FROM   students;

-- A4: email.com students who enrolled on/after 1-JAN-2024 (STUDENTS.enrollment_date)

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM   students
WHERE  email LIKE '%@email.com'
AND    enrollment_date >= DATE '2024-01-01'
ORDER  BY enrollment_date;

--section B

-- B1: Average salary per department, highest first

SELECT department,
ROUND(AVG(salary), 2) AS avg_salary
FROM   employees
GROUP  BY department
ORDER  BY avg_salary DESC;

-- B2: Enrollment count per course; LEFT JOIN keeps courses with zero enrollments
---(COUNT on e.enrollment_id, not COUNT(*), so unmatched courses count as 0)

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM   courses c
LEFT   JOIN enrollments e ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_name
ORDER  BY enrollment_count DESC;

-- B3: Only courses with more than 5 enrollments (HAVING filters after grouping)

SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER  BY enrollment_count DESC;

-- B4: Average score per student, ignoring students with only NULL scores

SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1)             AS avg_score
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name;

-- B5: Highest, lowest and average GPA in one row

SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa)  AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM   students;

--section C

-- C1: Inner join across students, enrollments, courses

SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id;

-- C2: Every course with its department's budget; LEFT JOIN keeps courses with no matching department

SELECT c.course_name,
       c.department,
       d.budget
FROM   courses c
LEFT   JOIN departments d ON c.department = d.department_name;

-- C3: Self-join: employee next to their manager; NVL replaces NULL with 'No Manager'

SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM   employees e
LEFT   JOIN employees m ON e.manager_id = m.employee_id;

-- C4: Students with no enrollments: LEFT JOIN, then keep rows where the enrollment side is missing

SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name
FROM   students s
LEFT   JOIN enrollments e ON e.student_id = s.student_id
WHERE  e.enrollment_id IS NULL;

-- C5: Each department, its manager's name, and its employee count (one row per department)

SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(emp.employee_id)                                 AS employee_count
FROM   departments d
LEFT   JOIN employees m   ON d.manager_id     = m.employee_id
LEFT   JOIN employees emp ON emp.department   = d.department_name
GROUP  BY d.department_id, d.department_name, m.first_name, m.last_name;

--Section D

-- D1: Students enrolled in CS202, using subqueries only (no join)

SELECT first_name, last_name
FROM   students
WHERE  student_id IN (SELECT student_id
                      FROM   enrollments
                      WHERE  course_id = (SELECT course_id
                                          FROM   courses
                                          WHERE  course_code = 'CS202'));

-- D2: Correlated subquery: courses whose average score beats the overall average
SELECT c.course_name, c.course_code
FROM   courses c
WHERE  (SELECT AVG(e.score)
        FROM   enrollments e
        WHERE  e.course_id = c.course_id)
       >
       (SELECT AVG(score) FROM enrollments)
ORDER  BY c.course_name;


-- D3: Highest-paid employee(s) in each department (correlated on department)
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary FROM   employees e
WHERE  e.salary = (SELECT MAX(e2.salary)
                   FROM   employees e2
                   WHERE  e2.department = e.department);


-- D4: Courses that have never had an enrollment (NOT IN with a subquery)

SELECT course_name
FROM   courses
WHERE  course_id NOT IN (SELECT course_id FROM enrollments);

--section E

-- E1: Add advisor_id to STUDENTS with a foreign key to EMPLOYEES

ALTER TABLE students
  ADD (advisor_id NUMBER,
       CONSTRAINT fk_students_advisor
         FOREIGN KEY (advisor_id) REFERENCES employees(employee_id));

-- E2: Give Engineering employees a 5% raise

UPDATE employees
SET    salary = salary * 1.05
WHERE  department = 'Engineering';
COMMIT;

-- E3a: Preview the rows the DELETE will affect (run this first) and Delete exactly those rows

SELECT enrollment_id, student_id, course_id, grade, score, status
FROM   enrollments
WHERE  status = 'Active'
AND    grade  = 'C'
AND    score  < 73
ORDER  BY enrollment_id;
DELETE FROM enrollments
WHERE  status = 'Active'
AND    grade  = 'C'
AND    score  < 73;

-- E4a: View listing students with GPA >= 3.7, best first,check the view

CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM   students
WHERE  gpa >= 3.7
ORDER  BY gpa DESC;

SELECT * FROM honor_roll;

--Section F

--Bonus: RANK() students by GPA within their enrollment-date cohort.

SELECT first_name || ' ' || last_name AS student_name,        enrollment_date,        gpa,       
RANK() OVER (PARTITION BY enrollment_date
                    ORDER BY gpa DESC) AS gpa_rank
FROM   students
ORDER  BY enrollment_date, gpa_rank, student_name;

