--this file contains lines of SQL codes




-- SECTION A

-- Question A1

SELECT first_name, first_name, last_name, email FROM students WHERE gpa >= 3.5 ORDER BY gpa DESC;




-- Question A2

SELECT course_name, course_code, instructor FROM courses WHERE credits = 4 AND department LIKE 'Computer Science';




-- Question A3

SELECT first_name ||' '|| last_name AS "Student's names", 
    CASE WHEN gpa >= 3.7 THEN 'Honors'
        WHEN gpa >=3.0 THEN 'Good'
        ELSE 'Probation'
    END AS Performance
FROM STUDENTS;


-- Question A4

SELECT first_name||' '||last_name AS "Students whose email domain is email.com and enrolled on or after 1-JAN-2024"
FROM students
WHERE email LIKE '%email.com' AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


-- SECTION B

-- Question B1

SELECT department, ROUND(AVG(SALARY), 2) FROM employees GROUP BY department ORDER BY AVG(SALARY) DESC


-- Question B2

SELECT c.course_name, COUNT(e.course_id) AS "Enrollment Count" FROM courses c 

LEFT JOIN enrollments e ON c.course_id = e.course_id

GROUP BY c.course_id, c.course_name
ORDER BY COUNT(e.course_id) DESC





-- Question B3


SELECT c.course_name, COUNT(e.course_id) FROM courses c 
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING(COUNT(e.course_id) > 5)



-- Question B4

SELECT s.first_name||' '||s.last_name AS "Full Names", ROUND(AVG(e.score), 1) AS "Average Score"
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL     
GROUP BY e.student_id, s.student_id, s.first_name, s.last_name


-- Question B5

SELECT MAX(score) AS "Highest Score", MIN(score) AS "Lowest Score", AVG(score) AS "Average Score" FROM enrollments




-- SECTION C



-- Question C1

SELECT s.first_name||' '||s.last_name AS "Full Names", c.course_name AS "Course Name", e.grade AS "Grades"
FROM enrollments e
INNER JOIN students s ON e.student_id = s.student_id
INNER JOIN courses c ON e.course_id = c.course_id



-- Question C2
SELECT c.course_name, d.budget FROM courses c
LEFT JOIN departments d ON c.department = d.department_name



-- Question C3
SELECT e.first_name||' '||e.last_name AS "Employee", NVL(m.first_name, 'No manager') AS "Manager" FROM employees e
LEFT JOIN employees m ON e.employee_id = m.manager_id


-- Question C4
SELECT s.first_name, s.student_id FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL


-- Question C5
SELECT d.department_name, m.first_name AS "Manager",COUNT(e.employee_id) AS "Num Employees" FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, m.first_name;





-- SECTION D


-- Question D1
SELECT first_name||' '||last_name AS "Student Who Enrolled PL/SQL Programming"
FROM students
WHERE student_id IN (
    SELECT student_id FROM enrollments
    WHERE course_id IN (
        SELECT course_id FROM courses
        WHERE course_code = 'CS202'
    )
)




-- Question D2
SELECT course_name FROM courses
WHERE course_id IN (
    SELECT course_id FROM enrollments
    WHERE score > (SELECT AVG(score) FROM enrollments) 
    )



-- Question D3
SELECT first_name||' '||last_name AS "Employee with the highest Salary", salary FROM employees
WHERE salary = (SELECT MAX(salary) FROM employees)



-- Question D4
SELECT course_id, course_name FROM courses
WHERE course_id IN (
 SELECT course_id FROM enrollments
 WHERE enrollment_id IS NULL
    )


--SECTION E


-- Question E1
ALTER TABLE students ADD advisor_id NUMBER
REFERENCES employees(employee_id)



-- Question E2
UPDATE employees SET salary = salary + (salary*5/100)
WHERE department = 'Engineering'




-- Question E3

--FOR CONFIRMATION
SELECT * FROM enrollments WHERE status ='Active' AND grade = 'C' AND score < 73 

--For Deletion
DELETE FROM enrollments
WHERE status ='Active' AND grade = 'C' AND score < 73 




-- Question E4

--- VIEW CREATION
CREATE VIEW honor_roll AS 
SELECT first_name||' '||last_name AS "Full Name", gpa AS "GPA", enrollment_date AS "Enrollment Date" FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC


--- CHECK VIEW
SELECT * FROM honor_roll




-- SECTION F 

-- Question F1
SELECT s.first_name || ' ' || s.last_name AS "Student Name", s.enrollment_date, s.gpa,
    RANK() OVER (PARTITION BY s.enrollment_date ORDER BY s.gpa DESC) AS "Rank"
    FROM students s;











