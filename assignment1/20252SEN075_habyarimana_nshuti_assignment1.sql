/*
===============================================================================
Student: HABYARIMANA NSHUTI Remy
Student ID: 20252SEN075
Branch: 20252SEN075_habyarimana_nshuti_assignment1
===============================================================================
*/
-- ============================================================================
-- SECTION A: FILTERING, SORTING, AND EXPRESSIONS
-- ============================================================================

-- A1. Return the requested student columns for GPA >= 3.5, highest GPA first.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2. Return only Computer Science courses carrying four credits.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4
ORDER BY course_name;

-- A3. Use CASE to classify every student according to the assignment GPA bands.
SELECT first_name || ' ' || last_name AS student_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students
ORDER BY last_name, first_name;

-- A4. Filter on STUDENTS.enrollment_date and the email.com domain.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM students
WHERE LOWER(SUBSTR(email, INSTR(email, '@') + 1)) = 'email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date, last_name, first_name;

-- ============================================================================
-- SECTION B: AGGREGATION AND GROUPING
-- ============================================================================

-- B1. Keep every department, including departments with no employees.
SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_id, d.department_name
ORDER BY average_salary DESC NULLS LAST;

-- B2. Count enrollment rows per course and retain courses with zero enrollments.
SELECT c.course_name,
       COUNT(en.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments en
       ON en.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC, c.course_name;

-- B3. Use HAVING to retain only courses with more than five enrollment rows.
SELECT c.course_name,
       COUNT(en.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments en
       ON en.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(en.enrollment_id) > 5
ORDER BY enrollment_count DESC, c.course_name;

-- B4. AVG ignores NULL scores; the HAVING clause excludes students without a score.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(en.score), 1) AS average_score
FROM students s
JOIN enrollments en
  ON en.student_id = s.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(en.score) > 0
ORDER BY student_name;

-- B5. Calculate all three GPA statistics in one aggregate query.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- ============================================================================
-- SECTION C: JOINS
-- ============================================================================

-- C1. Use inner joins across ENROLLMENTS, STUDENTS, and COURSES.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       en.grade
FROM enrollments en
JOIN students s
  ON s.student_id = en.student_id
JOIN courses c
  ON c.course_id = en.course_id
ORDER BY student_name, c.course_name;

-- C2. Use a left join so courses remain visible when no department matches.
SELECT c.course_name,
       d.budget AS department_budget
FROM courses c
LEFT JOIN departments d
  ON d.department_name = c.department
ORDER BY c.course_name;

-- C3. Self-join EMPLOYEES to show each employee and their manager.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
  ON m.employee_id = e.manager_id
ORDER BY employee_name;

-- C4. Use an outer join and filter the missing ENROLLMENTS side (no subquery).
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments en
  ON en.student_id = s.student_id
WHERE en.enrollment_id IS NULL
ORDER BY s.last_name, s.first_name;

-- C5. Return one row per department, including departments with zero employees.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
  ON m.employee_id = d.manager_id
LEFT JOIN employees e
  ON e.department = d.department_name
GROUP BY d.department_id, d.department_name,
         m.first_name, m.last_name
ORDER BY d.department_name;

-- ============================================================================
-- SECTION D: SUBQUERIES
-- ============================================================================

-- D1. Use IN with a subquery; do not join the three tables for this task.
SELECT first_name, last_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id IN (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
)
ORDER BY last_name, first_name;

-- D2. Correlate each course to its own enrollment-score average and compare it
--     with the overall average score across all non-NULL enrollment scores.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(en.score)
    FROM enrollments en
    WHERE en.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
)
ORDER BY c.course_name;

-- D3. Correlated subquery: retain employees whose salary equals their own
--     department's maximum salary. Ties are intentionally included.
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
)
ORDER BY e.department, e.first_name, e.last_name;

-- D4. IN with a subquery identifies course IDs absent from all enrollments.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
)
ORDER BY course_name;

-- ============================================================================
-- SECTION E: DATA DEFINITION AND MANIPULATION
-- ============================================================================

-- E1. Add the advisor_id column and enforce its reference to EMPLOYEES.
--     Run this DDL once. Oracle implicitly commits around DDL statements.
ALTER TABLE students
    ADD (advisor_id NUMBER);

ALTER TABLE students
    ADD CONSTRAINT fk_students_advisor
    FOREIGN KEY (advisor_id)
    REFERENCES employees (employee_id);

-- E2. Raise every Engineering employee's salary by 5%.
--     Check the affected rows first if desired; COMMIT/ROLLBACK is your choice.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3a. Preview exactly the rows that meet the DELETE condition.
SELECT enrollment_id, student_id, course_id, status, grade, score
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73
ORDER BY enrollment_id;

-- E3b. Delete the same rows only after reviewing the preview above.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E2 and E3 are intentionally not committed here.
-- After checking the results, execute COMMIT; to keep changes or ROLLBACK;
-- to undo the DML changes. (DDL in E1 is committed by Oracle.)

-- E4. Create a view for students with GPA >= 3.7, with the requested columns.
--     The ORDER BY is included in the view definition as requested.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4 verification query requested by the assignment.
SELECT * FROM honor_roll;

-- ============================================================================
-- SECTION F: BONUS
-- ============================================================================

-- F1. Rank students within each distinct STUDENTS.enrollment_date cohort.
--     RANK gives tied GPAs the same rank and leaves gaps after ties.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank, student_name;


