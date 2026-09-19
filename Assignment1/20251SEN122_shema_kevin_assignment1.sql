----<SECTION A>----

----<Q1: List students with a GPA of 3.5 or higher, ordered by GPA descending>----

SELECT
    first_name,
    last_name,
    email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


----<Q2: List Computer Science courses with 4 credits>----

SELECT
    course_name,
    course_code,
    instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;


----<Q3: Assign each student a standing based on their GPA>----

SELECT
    first_name,
    last_name,
    CASE
        WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >= 3.0 THEN 'Good'
        ELSE 'Probation'
    END AS standing
FROM students;


----<Q4: List students with an @email.com domain who enrolled on or after 01-JAN-2024>----

SELECT
    first_name,
    last_name,
    enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= TO_DATE('01-JAN-2024', 'DD-MON-YYYY')
ORDER BY enrollment_date;


----<SECTION B>----

----<Q1: Show the average salary for each department, ordered by average salary descending>----

SELECT
    e.department,
    ROUND(AVG(e.salary), 2) AS average_salary
FROM employees e
GROUP BY e.department
ORDER BY average_salary DESC;


----<Q2: Show every course and its enrollment count, including courses with zero enrollments>----

SELECT
    c.course_name,
    COUNT(e.student_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY
    c.course_id,
    c.course_name
ORDER BY enrollment_count DESC;


----<Q3: List courses with more than 5 enrollments using HAVING>----

SELECT
    c.course_name,
    COUNT(e.student_id) AS enrollment_count
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY
    c.course_id,
    c.course_name
HAVING COUNT(e.student_id) > 5;


----<Q4: Show each student's full name and average score for students with at least one non-NULL score>----

SELECT
    s.first_name || ' ' || s.last_name AS full_name,
    ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name;


----<Q5: Find the highest, lowest, and average GPA across all students>----

SELECT
    MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


----<SECTION C>----

----<C1: List every enrollment with the student's full name, course name, and grade>----

SELECT
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_name,
    e.grade
FROM enrollments e
INNER JOIN students s
    ON e.student_id = s.student_id
INNER JOIN courses c
    ON e.course_id = c.course_id;


----<C2: List every course and its department budget, including courses with no matching department>----

SELECT
    c.course_name,
    c.course_code,
    d.department_name,
    d.budget
FROM courses c
LEFT JOIN departments d
    ON c.department = d.department_name;


----<C3: List every employee alongside their manager>----

SELECT
    e.first_name || ' ' || e.last_name AS employee_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
    ON e.manager_id = m.employee_id;


----<C4: List students who have no enrollment records>----

SELECT
    s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.student_id IS NULL;


----<C5: List every department, its manager, and the number of employees in that department>----

SELECT
    d.department_name,
    NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
    COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
    ON d.manager_id = m.employee_id
LEFT JOIN employees e
    ON d.department_name = e.department
GROUP BY
    d.department_id,
    d.department_name,
    m.first_name,
    m.last_name
ORDER BY d.department_name;


----<SECTION D>----

----<D1: List students enrolled in CS202 using subqueries only>----

SELECT
    first_name || ' ' || last_name AS student_name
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


----<D2: List courses whose average enrollment score is above the overall average score>----

SELECT
    c.course_name,
    c.course_code
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);


----<D3: Find employees with the highest salary in their own department>----

SELECT
    first_name || ' ' || last_name AS employee_name,
    salary,
    department
FROM employees e
WHERE salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);


----<D4: List courses that have never appeared in the enrollments table>----

SELECT
    course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
);


----<SECTION E>----

----<E1: Add advisor_id to students as a foreign key referencing employees>----

ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_student_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);


----<E2: Increase the salary of every Engineering employee by 5%>----

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';


----<E3: Preview the enrollments that will be deleted>----

SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;


----<E3: Delete active enrollments with grade C and score below 73>----

DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;


----<E4: Create a view containing students with a GPA of 3.7 or higher>----

CREATE VIEW honor_roll AS
SELECT
    first_name || ' ' || last_name AS full_name,
    gpa,
    enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;


----<E4: Display the honor roll>----

SELECT *
FROM honor_roll;


----<SECTION F>----

----<F1: Rank students by GPA within each enrollment-date cohort>----

SELECT
    first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    RANK() OVER (
        PARTITION BY enrollment_date
        ORDER BY gpa DESC
    ) AS gpa_rank
FROM students
ORDER BY
    enrollment_date,
    gpa_rank;