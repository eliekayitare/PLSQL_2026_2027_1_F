--SECTION A
-- Query A1: Filter students with GPA >= 3.5 and sort descending by GPA
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- Query A2: Filter courses in the Computer Science department having 4 credits
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;



  -- Query A3: Classify student standing dynamically using a conditional CASE expression
SELECT 
    first_name || ' ' || last_name AS student_name,
    gpa,
    CASE 
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;



-- Query A4: Filter students by email pattern matching and enrollment date
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;


-- SECTION B

-- Query B1: Calculate average salary by department rounded to 2 decimal places 

SELECT d.department_name AS department_name,
       ROUND(AVG(e.salary), 2) AS avg_salary
FROM departments d
JOIN employees e
  ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY avg_salary DESC;

-- Query B2: Count enrollments per course including zero-enrollment courses using LEFT JOIN

SELECT 
    c.course_name,
    COUNT(e.enrollment_id) AS student_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY student_count DESC;


-- Query B3: Filter course aggregations using HAVING to display courses with > 5 enrollments
SELECT 
    c.course_name,
    COUNT(e.enrollment_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;


-- Query B4: Calculate student average score rounded to 1 decimal place, ignoring NULL scores
SELECT 
    s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;



-- Query b5:highest, lowest, and average(MAX, MIN, AVG )GPA across all students
SELECT 
    MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


--SECTION c

-- Query C1: Multi-table INNER JOIN across students, enrollments, and courses
SELECT 
    s.first_name || ' ' || s.last_name AS student_full_name,
    c.course_name,
    e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;


-- Query C2: Outer join courses to departments on department name to preserve all courses
SELECT 
    c.course_name,
    c.department,
    d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;


-- Query C3: Self-join employees to resolve manager hierarchy with NVL fallback
SELECT 
    e.first_name || ' ' || e.last_name AS employee_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;



-- Query C4: Outer join anti-pattern (LEFT JOIN ... WHERE key IS NULL) to find unenrolled students
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;


-- Query C5: Multi-join with aggregation to report department, manager name, and headcount
SELECT 
    d.department_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
    COUNT(e.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;

--SECTION d


-- Query D1: Subquery to find student names enrolled in the course PL/SQL Programming (CS202)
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


-- Query D2: Using a correlated subquery to list every course whose average enrollment score is above the overall average score
SELECT c.course_id, c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);

-- Query D3: Finding the employee(s) with the highest salary in their own department using a correlated subquery

SELECT e.employee_id, e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(emp.salary)
    FROM employees emp
    WHERE emp.department = e.department
);



-- Query D4: Using a subquery to list the names of courses that have never had a single enrollmentllments

SELECT course_id, course_code, course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);


--SECTION E


-- Query E1: Add advisor_id column to students referencing employees(employee_id)

ALTER TABLE students 
ADD advisor_id NUMBER 
CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);


-- Query E2: Raise salary by 5% for all employees in the Engineering department

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- Query E3 (Verification): Confirm active enrollments with grade C and score below 73

SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- Query E3 (Delete): Delete active enrollments with grade C and score below 73

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

  -- Query E4 (Create View): Create honor_roll view for students with GPA 3.7 or above

CREATE OR REPLACE VIEW honor_roll AS
SELECT 
    first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- Query E4 (Test View): Select all rows from honor_roll view to verify output

SELECT * FROM honor_roll;

--SECTION F


-- Query F1: Rank students by GPA within their enrollment cohort using DENSE_RANK()
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date,

    gpa,
    DENSE_RANK() OVER (
        PARTITION BY enrollment_date 
        ORDER BY gpa DESC
    ) AS cohort_rank
FROM students;
