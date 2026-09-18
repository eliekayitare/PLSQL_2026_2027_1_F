-- INSY 8311 Database Development with PL/SQL
-- Assignment 1: SQL queries
-- Ishimwe Ghislain - 20251SEN170

-- SECTION A - Filtering, Sorting, Expressions

-- A1 - students with gpa 3.5 or higher, highest gpa first
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2 - CS courses that are 4 credits
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
AND credits = 4;

-- A3 - gpa standing report using CASE
SELECT first_name, last_name, gpa,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;

-- A4 - students with email.com addresses who enrolled from 2024 onward
-- using enrollment_date from students table like the task said, not enrollments
SELECT first_name, last_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


-- SECTION B - Aggregation and Grouping

-- B1 - avg salary by department
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- B2 - how many students per course, need left join so courses with
-- 0 enrollments still show instead of getting dropped
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;

-- B3 - same as B2 but only courses with more than 5 enrollments
-- using HAVING because we're filtering on the count, not a raw column
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

-- B4 - avg score per student, only ones with at least 1 graded enrollment
SELECT s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
GROUP BY s.first_name || ' ' || s.last_name
HAVING COUNT(e.score) > 0
ORDER BY avg_score DESC;

-- B5 - max, min, avg gpa in one query
SELECT MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


-- SECTION C - Joins

-- C1 - every enrollment with student name, course name and grade
SELECT s.first_name || ' ' || s.last_name AS full_name,
    c.course_name,
    e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;

-- C2 - course with the budget of the department that runs it
-- left join in case a course's department text doesn't match any department row
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- C3 - self join employees to their manager
-- first attempt below used NVL on the concatenated name and it did not work,
-- turns out oracle treats NULL || 'text' as just an empty string not NULL
-- so NVL never caught it. had to check m.employee_id (the actual join column)
-- for null before doing the concatenation instead
SELECT e.first_name || ' ' || e.last_name AS employee_name,
    CASE WHEN m.employee_id IS NULL THEN 'No Manager'
         ELSE m.first_name || ' ' || m.last_name
    END AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id
ORDER BY employee_name;

-- C4 - students with zero enrollments
-- left join then check where the enrollment side is null (no match found)
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;
-- came back empty, every student in the data has at least 1 enrollment

-- C5 - department, its manager, and employee count, one row each
-- used a scalar subquery for the count so joining on department doesn't
-- multiply the manager row
SELECT d.department_name,
    m.first_name || ' ' || m.last_name AS manager_name,
    (SELECT COUNT(*) FROM employees e WHERE e.department = d.department_name) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id;


-- SECTION D - Subqueries

-- D1 - students in PL/SQL Programming (CS202), subquery only, no joins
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

-- D2 - courses with avg score above the overall avg score
-- correlated subquery, inner one links back to c.course_id from the outer query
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

-- D3 - top paid employee in each department, correlated subquery
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
)
ORDER BY e.department;

-- D4 - courses that never had an enrollment, using IN/NOT IN
-- added IS NOT NULL in the subquery just in case, since NOT IN silently
-- returns nothing if the subquery has even one NULL in it
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);
-- also came back empty, every course has been enrolled in at least once


-- SECTION E - Data Definition and Manipulation

-- E1 - add advisor_id column referencing employees
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);

-- E2 - 5% raise for Engineering dept
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3 - delete active enrollments with grade C and score under 73
-- checked with a select first before deleting anything
SELECT enrollment_id, student_id, course_id, grade, score, status
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

-- E4 - honor_roll view, gpa 3.7 and up
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- check the view works
SELECT * FROM honor_roll;


-- SECTION F - Bonus, window function

-- F1 - rank students by gpa inside their own enrollment_date group
-- partition resets the ranking for each enrollment date, RANK so ties share a rank
SELECT first_name || ' ' || last_name AS full_name,
    enrollment_date,
    gpa,
    RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;


-- commit everything from section E (alter, update, delete, view)
COMMIT;
