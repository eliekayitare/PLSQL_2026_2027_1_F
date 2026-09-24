
-- A1: List first name, last name, email of students with GPA >= 3.5, ordered high to low.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: List Computer Science courses carrying 4 credits with course name, code, instructor.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' 
  AND credits = 4;

-- A3: Use CASE to categorize standing: Honors (GPA>=3.7), Good (3.0-3.69), Probation (<3.0).
SELECT 
    first_name || ' ' || last_name AS student_name,
    CASE 
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;

-- A4: Email domain email.com AND enrolled on/after 01-JAN-2024 (from STUDENTS table).
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;


-- B1: Average salary per department rounded to 2 decimal places, descending.
SELECT 
    department,
    ROUND(AVG(salary), 2) AS avg_salary
FROM employees 
GROUP BY department
ORDER BY avg_salary DESC;

-- B2: Count enrolled students per course (include zero enrollments with LEFT JOIN).
SELECT 
    c.course_name,
    COUNT(e.student_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: Courses with more than 5 enrollments using HAVING.
SELECT 
    c.course_name,
    COUNT(e.student_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.student_id) > 5;

-- B4: Average non-NULL score per student rounded to 1 decimal place.
SELECT 
    s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5: Highest, lowest, and average GPA across all students in a single query.
SELECT 
    MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


-- C1: Inner join across students, enrollments, and courses.
SELECT 
    s.first_name || ' ' || s.last_name AS student_full_name,
    c.course_name,
    e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;

-- C2: List courses with department budgets (LEFT JOIN to keep unmatched courses).
SELECT 
    c.course_name,
    d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- C3: Self-join on EMPLOYEES to map employees to managers, handling NULLs with NVL.
SELECT 
    e.first_name || ' ' || e.last_name AS employee_name,
    nvl(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- C4: Students with zero enrollments using an anti-join pattern (LEFT JOIN + IS NULL filter).
SELECT 
    s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5: Department info: department name, manager name, and total employee count.
SELECT 
    d.department_name,
    nvl(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
    COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;


-- D1: Students in "PL/SQL Programming" (CS202) using subqueries instead of joins.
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

-- D2: Courses where average score is greater than overall average score across all enrollments.
SELECT course_name 
FROM courses 
WHERE course_id IN (
    SELECT course_id 
    FROM enrollments 
    GROUP BY course_id 
    HAVING AVG(score) > (SELECT AVG(score) FROM enrollments)
);


-- D3: Employee(s) earning highest salary in their respective department.
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(salary)
    FROM employees emp
    WHERE emp.department = e.department
);

-- D4: Courses with zero enrollments using IN with a subquery.
SELECT course_name 
FROM courses 
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);


-- E1: Add foreign key column advisor_id to STUDENTS referencing EMPLOYEES.
ALTER TABLE students 
ADD advisor_id NUMBER 
CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);

-- E2: Increase salary by 5% for Engineering department.
UPDATE employees 
SET salary = salary * 1.05 
WHERE department = 'Engineering';

-- E3 Verification Step: SELECT to preview rows affected before deletion.
SELECT * FROM enrollments 
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E3 Execution Step: DELETE matching rows.
DELETE FROM enrollments 
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E4: Create honor_roll view for students with GPA >= 3.7.
CREATE VIEW honor_roll AS
SELECT 
    first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- Query to verify honor_roll view:
SELECT * FROM honor_roll;


-- F1: Rank students by GPA within their enrollment date cohort using RANK().
SELECT 
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;