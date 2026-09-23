
   


 SECTION A: Filtering, Sorting, and Expressions 

A1  List first name, last name, email for GPA >= 3.5 ordered by GPA desc
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

 A2 : List 4-credit courses in "Computer Science"
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' 
  AND credits = 4;

A3  Student Standing using CASE statement
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE 
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

 A4 : Filter email domain 'email.com' and enrollment_date >= 01-JAN-2024
SELECT first_name || ' ' || last_name AS student_name, 
       enrollment_date
FROM students
WHERE email LIKE '%@email.com' 
  AND enrollment_date >= TO_DATE('2024-01-01', 'YYYY-MM-DD')
ORDER BY enrollment_date ASC;



 SECTION B: Aggregation and Grouping 
SELECT department, 
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;
 B2 : Course enrollment count including 0 enrollments
SELECT c.course_name, 
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

 B3: Courses with more than 5 enrollments using HAVING
SELECT c.course_name, 
       COUNT(e.enrollment_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;

B4 : Average enrollment score per student for non-NULL scores
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

 B5 : Highest, lowest, and average GPA across all students
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

 SECTION C: Joins (

 C1 : Inner join across students, courses, and enrollments
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;

 C2 : Course and department budget using LEFT JOIN
SELECT c.course_name, 
       d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

C3 : Self-join on EMPLOYEES for Manager names
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

C4 : Students with no enrollments using JOIN (no subqueries)
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

 C5 : Department details: Manager name & employee count
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;



SECTION D: Subqueries (20 pts)

 D1 : Students in CS202 using subquery
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202')
);

 D2 : Courses with average score higher than global average score
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(score) 
    FROM enrollments e 
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score) 
    FROM enrollments
);

 D3 : Highest paid employee per department using correlated subquery
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(salary)
    FROM employees
    WHERE department = e.department
);

 D4 : Unenrolled courses using NOT IN with subquery
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);



SECTION E: Data Definition & Manipulation 


E1 : Add advisor_id column referencing employees
ALTER TABLE students 
ADD advisor_id NUMBER 
CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);

E2  5% Salary raise for Engineering department
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

E3 : Verification SELECT followed by DELETE
SELECT * 
FROM enrollments 
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;

DELETE FROM enrollments 
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;

 E4 : Honor Roll View creation and SELECT test
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

SELECT * FROM honor_roll;



 SECTION F: Bonus
 F1 : Rank students by GPA within their enrollment date cohort
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;