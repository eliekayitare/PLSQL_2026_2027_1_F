--SECTION A
--A1
--SELECT first_name, last_name, email FROM students WHERE gpa >= 3.5 ORDER BY gpa DESC;

--A2
--SELECT course_name, course_code, instructor FROM courses WHERE department = 'Computer Science' AND credits = 4;

--A3
--SELECT first_name || ' ' || last_name AS student_name,
--    gpa, 
--CASE 
--WHEN gpa>=3.7 AND gpa<=4.0 THEN 'Honors' 
--WHEN gpa>= 3.0 AND gpa<3.7 THEN 'Good' 
--WHEN gpa<3.0 AND gpa>=0 THEN 'Probation'
--else 'INVALID'
--end as Standing
--FROM students

--A4
--SELECT first_name || ' ' || last_name AS student_name, enrollment_date
--FROM students
--WHERE email LIKE '%@email.com'
--AND enrollment_date >= DATE '2024-01-01'
--ORDER BY enrollment_date;

--Section B
--B1
--SELECT d.department_name, ROUND(AVG(e.salary),2)AS avg_salary 
--FROM employees e JOIN departments d ON e.department=d.department_name
--GROUP BY d.department_name
--ORDER BY avg_salary DESC;

--B2
--SELECT c.course_name, COUNT(e.enrollment_id) AS Enrollment_count 
--FROM courses c LEFT JOIN enrollments e ON c.course_id=e.course_id
--GROUP BY c.course_name
--ORDER BY enrollment_count DESC;

--B3
--SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
--FROM courses c
--JOIN enrollments e ON c.course_id = e.course_id
--GROUP BY c.course_name
--HAVING COUNT(e.enrollment_id) > 5;

--B4
--SELECT s.first_name || ' ' || s.last_name AS full_name,
--ROUND(AVG(e.score), 1) AS average_score
--FROM students s
--JOIN enrollments e ON s.student_id = e.student_id
--WHERE e.score IS NOT NULL
--GROUP BY s.student_id, s.first_name, s.last_name;

--B5
--SELECT
--    MAX(gpa) AS highest_gpa,
--    MIN(gpa) AS lowest_gpa,
--    ROUND(AVG(gpa), 2) AS average_gpa
--FROM students;

--SECTION C
--C1
--SELECT s.first_name ||' '|| s.last_name AS student_full_name, c.course_name, e.grade
--FROM enrollments e JOIN students s ON e.student_id = s.student_id
--JOIN courses c ON e.course_id = c.course_id;

--C2
--SELECT
--    c.course_name,
--    d.budget AS department_budget
--FROM courses c
--LEFT JOIN departments d ON c.department = d.department_name;

--C3
--SELECT
--    emp.first_name || ' ' || emp.last_name AS employee_name,
--    NVL(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name
--FROM employees emp
--LEFT JOIN employees mgr ON emp.manager_id = mgr.employee_id;

--C4
--SELECT
--    s.first_name || ' ' || s.last_name AS student_name
--FROM students s
--LEFT JOIN enrollments e ON s.student_id = e.student_id
--WHERE e.student_id IS NULL;

--C5
--SELECT
--    d.department_name,
--    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
--    COUNT(emp.employee_id) AS employee_count
--FROM departments d
--LEFT JOIN employees m ON d.manager_id = m.employee_id
--LEFT JOIN employees emp ON emp.department = d.department_name
--GROUP BY d.department_name, m.first_name, m.last_name;

--Section D
--D1
--SELECT first_name || ' ' || last_name AS student_name
--FROM students
--WHERE student_id IN (
--    SELECT student_id
--    FROM enrollments
--    WHERE course_id = (
--        SELECT course_id FROM courses WHERE course_code = 'CS202'
--    )
--);

--D2
--SELECT c.course_name
--FROM courses c
--WHERE (SELECT AVG(e.score) FROM enrollments e WHERE e.course_id = c.course_id)
--      > (SELECT AVG(score) FROM enrollments);
      
--D3
--SELECT
--    e1.first_name || ' ' || e1.last_name AS employee_name,
--    e1.department,e1.salary
--FROM employees e1
--WHERE e1.salary = (SELECT MAX(e2.salary)
--    FROM employees e2
--    WHERE e2.department = e1.department);
    
--D4
-- SELECT course_name
-- FROM courses
-- WHERE course_id NOT IN (
--     SELECT course_id FROM enrollments WHERE course_id IS NOT NULL
-- );


--Section E
--E1
--ALTER TABLE students
--ADD advisor_id NUMBER REFERENCES employees(employee_id);

--E2
--UPDATE employees
--SET salary = salary * 1.05
--WHERE department = 'Engineering';

--E4
--SELECT *
--FROM enrollments
--WHERE status = 'Active'
--  AND grade = 'C'
--  AND score < 73;
-- 
--DELETE FROM enrollments
--WHERE status = 'Active'
--  AND grade = 'C'
--  AND score < 73;

--E4
--CREATE VIEW honor_roll AS
--SELECT
--    first_name || ' ' || last_name AS full_name,
--    gpa,
--    enrollment_date
--FROM students
--WHERE gpa >= 3.7
--ORDER BY gpa DESC;
-- 
--SELECT * FROM honor_roll;

--Section F
--F1
--SELECT
--    first_name || ' ' || last_name AS student_name,
--    enrollment_date, gpa,
--    RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
--FROM students;
