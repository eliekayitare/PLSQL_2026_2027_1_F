-- q1: select first name, last name, and email sorted by GPA descending.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- q2: Retrieves courses in "Computer Science" offering 4 credits, showing course name, code, and instructor.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

-- Q3: Uses CASE to evaluate GPA ranges and categorize student standing as Honors, Good, or Probation.
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE 
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- Q4: Filters students with email domain 'email.com' enrolled on/after Jan 1, 2024, sorted by enrollment date.
SELECT first_name || ' ' || last_name AS student_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com' 
  AND enrollment_date >= TO_DATE('01-JAN-2024', 'DD-MON-YYYY')
ORDER BY enrollment_date ASC;


-- SECTION B: Aggregation and Grouping 

--Q1: Calculate the avg saary and use round
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- Q2: Counts enrolled students per course using LEFT JOIN.
SELECT c.course_name, COUNT(e.enrollment_id) AS total_enrolled
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY total_enrolled DESC;

-- B3: Filters courses with strictly more than 5 enrollments using HAVING.
SELECT c.course_name, COUNT(e.enrollment_id) AS total_enrolled
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;

-- B4: Calculates average score per sttudent.
SELECT s.first_name || ' ' || s.last_name AS student_name, 
       ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5: more about using the aggregate functtion
SELECT MAX(gpa) AS highest_gpa, 
       MIN(gpa) AS lowest_gpa, 
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


--SECTION C

-- Q1: Using inner join
SELECT s.first_name || ' ' || s.last_name AS student_name, 
       c.course_name, 
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;

-- Q2: Left outer join matching course departments with department budgets.
SELECT c.course_name, c.department, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- Q3: Self-join on employees to show employee name alongside manager name, replacing NULL with 'No Manager'.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- Q4: Outer join filtering on missing right side (NULL enrollment) to find students with no enrollments.
SELECT s.first_name || ' ' || s.last_name AS student_name, s.email
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

-- Q5: Aggregates employee count per department along with department manager details.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;



-- SECTION D: Subqueries (20 pts)


-- Q1: Subquery to list students enrolled in "PL/SQL Programming" (course code CS202).
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202')
);

-- Q2: Correlated subquery identifying courses whose avg score is higher than overall avg score.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(score) 
    FROM enrollments e 
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score) 
    FROM enrollments 
    WHERE score IS NOT NULL
);

-- Q3: Correlated subquery to find highest paid employee(s) within their respective departments.
SELECT e.first_name || ' ' || e.last_name AS employee_name, 
       e.department, 
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(salary)
    FROM employees
    WHERE department = e.department
);

-- Q4: Subquery using NOT IN to find courses with zero enrollments.
SELECT course_name, course_code
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);



-- SECTION E: Data Definition & Manipulation


-- Q1: Alters STUDENTS table to add foreign key referencing EMPLOYEES
ALTER TABLE students ADD advisor_id NUMBER REFERENCES employees(employee_id);

-- Q2: Updates employee salaries by increasing them by 5% for the Engineering department.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- Q3 Verification: SELECT query to preview rows targeted for removal.
SELECT * FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- Q3 Execution: Removes targeted active enrollments with grade 'C' and score < 73.
DELETE FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- Q4 Step 1: Creates honor_roll view for students with GPA >= 3.7.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- Q4 Step 2: Verification query to test the honor_roll to view view output.
SELECT * FROM honor_roll;


-- SECTION F

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;

COMMIT;