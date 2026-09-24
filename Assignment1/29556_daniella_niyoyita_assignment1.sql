A1
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
COMMENT:students with GPA 3.5 or higher, highest GPA
A2
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
COMMENT: selecting coursestaht belong in Computer Science department  where courses carrying 4 credits
A3
SELECT first_name, last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;
COMMENT:Classify students according to their GPA using case
A4
SELECT first_name, last_name, enrollment_date
FROM students
WHERE LOWER(email) LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;
comment: to display students names with an email that has domain name ending with .com and enrollment_date from STUDENTS as required
SECTION B
B1
SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS average_salary
FROM departments d
JOIN employees e
  ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY average_salary DESC;
 comment:  AVG calculates the mean salary, ROUND(..., 2) rounds it to 2 decimal places,GROUP BY creates one result for each department, and ORDER BY sorts
the departments from the highest average salary to the lowest.
 B2
SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
  ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
comment: Count the number of students enrolled in each course.
and left join keeps courses that have no enrollments, while COUNT(e.enrollment_id) and counts only the matching enrollment rows.
B3
SELECT c.course_name,
       COUNT(e.course_id) AS enrollment_count
FROM courses c
JOIN enrollments e
  ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.course_id) > 5
ORDER BY enrollment_count DESC;
comment:List only courses with more than 5 enrollments.
GROUP BY creates one group per course and HAVING filters the groups and after counting their enrollment records.
B4
-- Average score for students having at least one non-NULL score.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
  ON e.student_id = s.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0;
comment: -- Average score for students having at least one non-NULL score
B5
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
 comment: Select Highest, lowest, and average GPA from the student table
 SECTION C:
 C1
SELECT s.first_name || ' ' || s.last_name AS student_full_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;
cOMMENT: Display every enrollment with the student's full name,course name, and grade.
 using inner join connects students to enrollments and enrollments to courses.
 C2
SELECT c.course_name, d.budget
FROM courses c
LEFT JOIN departments d
  ON c.department = d.department_name;
comment:Keep every course even if its department has no matching budget.
C3
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
  ON e.manager_id = m.employee_id;
comment: Self-join employees to their managers.
C4
-- Find students with no enrollment records.
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e
  ON e.student_id = s.student_id
WHERE e.student_id IS NULL;
comment:Find students with no enrollment records using left join by joining the enrollment table with student table to dispaly 
the names of students with no enrollment
C5
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, m.first_name, m.last_name
ORDER BY d.department_name;
comment:Display every department, its manager's name, and the number of employees belonging to that department.
using left join to keep departments even when they have no employees.
SECTION D
D1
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
comment:  selcting student's names in order to Use subqueries to find students enrolled in CS202
D2
-- Compare each course average with the overall enrollment average.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e1.score)
    FROM enrollments e1
    WHERE e1.course_id = c.course_id
) > (
    SELECT AVG(e2.score)
    FROM enrollments e2
);
comment:The correlated subquery calculates the average score for the current course,
while the second subquery calculates the overall average score.
D3
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);
comment: Find the highest-paid employee(s) in each department.
D4
SELECT course_name
FROM courses
WHERE course_id IN (
    SELECT course_id
    FROM courses
    MINUS
    SELECT course_id
    FROM enrollments
);
comment:Use IN with a subquery to find courses with no enrollments.
SECTION E
E1
ALTER TABLE students
ADD (
    advisor_id NUMBER,
    CONSTRAINT fk_students_advisor
        FOREIGN KEY (advisor_id)
        REFERENCES employees(employee_id)
);
COMMENT:Add an advisor_id column to STUDENTS and make it a foreign key
referencing the employee_id column in EMPLOYEES.
E2
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
comment: Increase Engineering salaries by 5%.
E3
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
comment:First preview the rows that will be deleted if they are really there.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
comment:Then delete those rows
E4
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
comment:Create the honor_roll view.
--Check the view.
SELECT * FROM honor_roll;
SECTION F
F1
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
comment: Rank students by GPA within each enrollment-date cohort and PARTITION BY enrollment_date creates a separate ranking for each
distinct enrollment date, while RANK orders students by GPA from highest to lowest within each cohort.













 





