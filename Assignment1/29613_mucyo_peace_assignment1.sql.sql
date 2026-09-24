-- ============================================================
-- INSY 8311 - Assignment 1: SQL Mastery
-- REFERENCE SOLUTIONS - study these, then re-test against YOUR
-- own XEPDB1 instance and write your own comments/README.
-- (Table/column names below follow the assignment's naming;
--  adjust if your actual schema differs slightly.)
-- ============================================================


-- ================= SECTION A: Filtering, Sorting, Expressions =================

-- A1: Students with GPA >= 3.5, ordered highest to lowest
SELECT first_name, last_name, email
FROM STUDENTS
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- A2: 4-credit Computer Science courses
SELECT course_name, course_code, instructor
FROM COURSES
WHERE department = 'Computer Science'
  AND credits = 4;


-- A3: CASE expression for academic standing
SELECT
    first_name || ' ' || last_name AS student_name,
    gpa,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM STUDENTS;


-- A4: email.com domain, enrolled on/after 1-JAN-2024
SELECT
    first_name || ' ' || last_name AS student_name,
    enrollment_date
FROM STUDENTS
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


-- ================= SECTION B: Aggregation and Grouping =================

-- B1: Average salary per department, rounded, descending
SELECT
    department,
    ROUND(AVG(salary), 2) AS avg_salary
FROM EMPLOYEES
GROUP BY department
ORDER BY avg_salary DESC;


-- B2: Enrollment count per course, including zero-enrollment courses
-- (LEFT JOIN keeps courses with no matching ENROLLMENTS rows)
SELECT
    c.course_name,
    COUNT(en.enrollment_id) AS enrollment_count
FROM COURSES c
LEFT JOIN ENROLLMENTS en ON c.course_id = en.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;


-- B3: Courses with more than 5 enrollments (HAVING filters post-aggregation)
SELECT
    c.course_name,
    COUNT(*) AS enrollment_count
FROM COURSES c
JOIN ENROLLMENTS en ON c.course_id = en.course_id
GROUP BY c.course_name
HAVING COUNT(*) > 5;


-- B4: Average score per student, only students with >=1 non-null score
SELECT
    s.first_name || ' ' || s.last_name AS student_name,
    ROUND(AVG(en.score), 1) AS avg_score
FROM STUDENTS s
JOIN ENROLLMENTS en ON s.student_id = en.student_id
WHERE en.score IS NOT NULL
GROUP BY s.first_name, s.last_name;


-- B5: Highest, lowest, average GPA in one query
SELECT
    MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM STUDENTS;


-- ================= SECTION C: Joins =================

-- C1: Inner join across STUDENTS, ENROLLMENTS, COURSES
SELECT
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_name,
    en.grade
FROM ENROLLMENTS en
JOIN STUDENTS s ON en.student_id = s.student_id
JOIN COURSES c  ON en.course_id = c.course_id;


-- C2: Courses with department budget, keep courses even with no match
SELECT
    c.course_name,
    d.budget
FROM COURSES c
LEFT JOIN DEPARTMENTS d ON c.department = d.department_name;


-- C3: Self-join to show employee next to their manager
SELECT
    e.first_name || ' ' || e.last_name AS employee_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM EMPLOYEES e
LEFT JOIN EMPLOYEES m ON e.manager_id = m.employee_id;


-- C4: Students with zero enrollments (LEFT JOIN + IS NULL, no subquery)
SELECT
    s.first_name,
    s.last_name
FROM STUDENTS s
LEFT JOIN ENROLLMENTS en ON s.student_id = en.student_id
WHERE en.enrollment_id IS NULL;


-- C5: Department, its manager's name, and employee headcount - one row per dept
SELECT
    d.department_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
    COUNT(e.employee_id) AS employee_count
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES m ON d.manager_id = m.employee_id
LEFT JOIN EMPLOYEES e ON e.department = d.department_name
GROUP BY d.department_name, NVL(m.first_name || ' ' || m.last_name, 'No Manager');


-- ================= SECTION D: Subqueries =================

-- D1: Students enrolled in "PL/SQL Programming" (CS202), via subquery
SELECT first_name, last_name
FROM STUDENTS
WHERE student_id IN (
    SELECT student_id
    FROM ENROLLMENTS
    WHERE course_id = (
        SELECT course_id FROM COURSES WHERE course_code = 'CS202'
    )
);


-- D2: Courses whose average score beats the overall average (correlated subquery)
SELECT c.course_name
FROM COURSES c
WHERE (
    SELECT AVG(en.score)
    FROM ENROLLMENTS en
    WHERE en.course_id = c.course_id
) > (
    SELECT AVG(score) FROM ENROLLMENTS
);


-- D3: Top earner(s) within each department (correlated subquery)
SELECT
    e.first_name,
    e.last_name,
    e.department,
    e.salary
FROM EMPLOYEES e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM EMPLOYEES e2
    WHERE e2.department = e.department
);


-- D4: Courses that have never had an enrollment (IN with subquery)
SELECT course_name
FROM COURSES
WHERE course_id NOT IN (
    SELECT course_id FROM ENROLLMENTS WHERE course_id IS NOT NULL
);
-- Note: NOT IN is used here (rather than IN) because the task asks for the
-- courses NOT present in ENROLLMENTS; the extra IS NOT NULL guard avoids
-- NOT IN's well-known NULL trap if course_id in ENROLLMENTS can ever be null.


-- ================= SECTION E: Data Definition & Manipulation =================

-- E1: Add advisor_id column referencing EMPLOYEES
ALTER TABLE STUDENTS
ADD advisor_id NUMBER REFERENCES EMPLOYEES(employee_id);


-- E2: 5% raise for Engineering department employees
UPDATE EMPLOYEES
SET salary = salary * 1.05
WHERE department = 'Engineering';


-- E3a: SELECT to confirm which rows will be deleted (run this FIRST)
SELECT *
FROM ENROLLMENTS
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3b: DELETE the same rows once confirmed
DELETE FROM ENROLLMENTS
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;


-- E4a: Create honor_roll view
CREATE OR REPLACE VIEW honor_roll AS
SELECT
    first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM STUDENTS
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4b: Check the view
SELECT * FROM honor_roll;


-- ================= SECTION F: Bonus =================

-- F1: Rank students by GPA within their enrollment-date cohort
SELECT
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM STUDENTS;
