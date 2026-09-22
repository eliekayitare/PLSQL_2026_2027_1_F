-- A1: List first name, last name, and email of students with GPA >= 3.5, highest first
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: List Computer Science courses with 4 credits
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

-- A3: CASE report of every student's standing
SELECT first_name || ' ' || last_name AS student_name,
       CASE
         WHEN gpa >= 3.7 THEN 'Honors'
         WHEN gpa >= 3.0 THEN 'Good'
         ELSE 'Probation'
       END AS standing
FROM students;

-- A4: email.com students enrolled on/after 01-JAN-2024
SELECT first_name || ' ' || last_name AS student_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com' AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

-- B1: Department name ;and average salary, rounded to 2 dp, highest first
SELECT d.department_name, ROUND(AVG(e.salary), 2) AS avg_salary
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY avg_salary DESC

-- B2: Each course's name and enrollment count, including zero-enrollment courses
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;

-- B3: Courses with more than 5 enrollments
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

-- B4: Student full name and average score, only students with at least one non-NULL score
SELECT s.first_name || ' ' || s.last_name AS student_name, ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) >= 1;

-- B5: Highest, lowest, and average GPA in one row
SELECT MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa, ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1: Student full name, course name, grade for every enrollment (inner join)
SELECT s.first_name || ' ' || s.last_name AS student_name, c.course_name, e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;

-- C2: Every course with its department's budget, including unmatched courses
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d ON d.department_name = c.department;

-- C3: Each employee next to their manager's name, 'No Manager' if none
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

-- C4: Students with no enrollments at all (LEFT JOIN + IS NULL)
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.student_id IS NULL;

-- C5: Each department, its manager's name, and employee count
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, m.first_name, m.last_name
ORDER BY d.department_name;

-- D1: Names of students enrolled in CS202 using a subquery
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
  SELECT e.student_id
  FROM enrollments e
  JOIN courses c ON c.course_id = e.course_id
  WHERE c.course_code = 'CS202'
);

-- D2: Courses whose average score is above the overall average
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score) FROM enrollments e WHERE e.course_id = c.course_id) >
      (SELECT AVG(score) FROM enrollments);

-- D3: Employee(s) with the highest salary in their own department
SELECT e.first_name || ' ' || e.last_name AS employee_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
  SELECT MAX(e2.salary)
  FROM employees e2
  WHERE e2.department = e.department
);

-- D4: Courses that have never had an enrollment (NOT IN subquery)
SELECT course_name
FROM courses
WHERE course_id NOT IN (
  SELECT course_id FROM enrollments WHERE course_id IS NOT NULL
);

-- E1: Add advisor_id column to STUDENTS referencing employees(employee_id)
ALTER TABLE students ADD (advisor_id NUMBER);

ALTER TABLE students ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id) REFERENCES employees(employee_id);

-- E2: Raise salary by 5% for Engineering employees
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

COMMIT;

-- E3a: Preview rows to be deleted (Active, grade C, score < 73)
SELECT * FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E3b: Delete those rows
DELETE FROM enrollments
WHERE status = 'Active' AND grade = 'C' AND score < 73;

COMMIT;

-- E4a: Create view honor_roll (GPA >= 3.7, ordered by GPA descending)
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4b: Verify the view
SELECT * FROM honor_roll;

-- F1: Rank students by GPA within their enrollment_date cohort
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;