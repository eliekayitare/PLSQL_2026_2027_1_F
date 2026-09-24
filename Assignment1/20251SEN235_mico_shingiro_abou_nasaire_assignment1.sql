--Section A
--A1 This is for listing the first name, last name and email of all students
--with gpa of 3.5 or higher in descending order
select first_name, last_name, email
from students
where gpa >= 3.5
order by gpa desc;

--A2 I'm listing course name, course code and instructor of all courses in department of computer science that carry 4 credits 
select course_name,course_code,instructor from courses
where department='Computer Science' and credits = 4;

--A3 This uses case to produces the assigned title to
--certain range of gpa accordingly
select first_name,last_name,
case 
when gpa>=3.7 then 'Honors'
when gpa>3.0 and gpa<3.69 then 'Good'
else 'Probation'
end as grades_rank
from students;

--A4 We are going to list all students 
--whose email contains email.com and enrolled in or after 1-JAN-2024
select first_name,last_name,enrollment_date from students
where email like '%.com' and  enrollment_date >= '1-JAN-2024' ;

--Section B
--B1 We are going to display the department name and average salary the 
--employees rounding to the second decimal places in the descending order
select d.department_name, round(avg(e.salary),2) AS avg_salary
from departments d
join employees e on d.department_id = e.employee_id
group by d.department_id, d.department_name
order by avg_salary desc;

--B2 The query shows the  course name and the number of rows counting by course id in the descending order.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM COURSES c
LEFT JOIN ENROLLMENTS e on c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count desc;

--B3 While using having the query lists the courses having more than 5 enrollments.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

--B4 Full name and average of each student and their average score across the enrollment.
SELECT CONCAT(s.first_name, s.last_name) AS full_name,
ROUND(AVG(e.score), 1) AS avg_score
FROM STUDENTS s
JOIN ENROLLMENTS e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY avg_score DESC;

--B5 The average GPA across all students in a single query in it's column
SELECT 
    MAX(gpa) AS highest_gpa,
    MIN(gpa) AS lowest_gpa,
    ROUND(AVG(gpa), 2) AS average_gpa
FROM STUDENTS;

--SECTION C
--C1 list of student name course name and grade USING INNER JOIN.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
INNER JOIN students s ON s.student_id = e.student_id
INNER JOIN courses c ON c.course_id = e.course_id;

--C2 The query that lists the course name with department's budget.
SELECT c.course_name,d.budget
FROM COURSES c
LEFT JOIN DEPARTMENTS d ON c.department = d.department_name;

--C3 Employees name and their manager's name
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

--C4 List all students who have no enrollments at all using a JOIN 
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.student_id IS NULL;

--C5 List of department name ,manager name and number of employees in that department.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, m.first_name, m.last_name
ORDER BY d.department_name;

--SECTION D
--D1 Using a subquery, list names of students enrolled in "PL/SQL Programming" (CS202)
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
       SELECT e.student_id
       FROM enrollments e
       JOIN courses c ON c.course_id = e.course_id
       WHERE c.course_code = 'CS202'
     );
--D2  Using a correlated subquery, list course whose average enrollment score 
--is above the overall average score across all enrollments.
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score)
       FROM enrollments e
       WHERE e.course_id = c.course_id) >
      (SELECT AVG(score)
       FROM enrollments);
--D3 Employees with highest salary above overall in their department 
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
        SELECT MAX(e2.salary)
        FROM employees e2
        WHERE e2.department = e.department
      );

--D4  list the names of courses that have never had a single enrollment.
SELECT course_name
FROM COURSES
WHERE course_id NOT IN (
    SELECT DISTINCT course_id
    FROM ENROLLMENTS
    WHERE course_id IS NOT NULL
);

--SECTION E
-- E1 Add advisor_id column to STUDENTS referencing EMPLOYEES(employee_id)
ALTER TABLE students
ADD (advisor_id NUMBER);

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id) REFERENCES employees(employee_id);
--E2 UPDATE statement that raises the salary of every employee in the "Engineering" department by 5%. 
UPDATE EMPLOYEES
SET salary = salary * 0.05
WHERE department = 'Engineering';
--E3a Selecting enrollments with status = 'Active' and a grade of 'C' and a score below 73.
SELECT * 
FROM ENROLLMENTS
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;
  
--E3b Deleting enrollments with status = 'Active' and a grade of 'C' and a score below 73.
DELETE FROM ENROLLMENTS
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;
  commit;
  
--E4 Create View called honor_roll that shows the full name,
-- GPA, and enrollment date of every student with a GPA of 3.7 or above, ordered by GPA descending. 
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4b Verification query
SELECT * FROM honor_roll;

--SECTION F
--F1 using the rank() or dense_rank() rank students by GPA within their 
--own enrollment cohort (group by enrollment_date, treating each distinct date as a cohort I Showed student name, enrollment date, GPA, and rank
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
