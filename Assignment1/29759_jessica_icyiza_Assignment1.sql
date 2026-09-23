Section A: Filtering, Sorting, and Expressions (15 pts)
/*A1*/
SELECT FIRST_NAME,LAST_NAME,EMAIL FROM STUDENTS WHERE GPA>=3.5
ORDER BY GPA desc;
comment: A1 was for selecting the names of the student whose gpa is greater or equal to 3.5 from highest to lowest
/*A2*/
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;
comment: A2 was for listing courses that are in computer science department which have 4 credits.
 /*A3*/
SELECT first_name,
                                 CASE
                                     WHEN gpa >=3.7 THEN 'Honors'
                                     WHEN gpa >=3.0  THEN 'Good'
                                     WHEN gpa <3.0 THEN 'probation'
                                     ELSE 'invalid'
                                    END AS standing 
FROM students;
comment : A3 was  a case query where i had to display the student names whose in the 1st case where the gpa> 3.7 to be in honors, 2nd case was where the gpa>3.0 and the other case was if lessthan 3.0 it's probation
/*A4*/
SELECT first_name,enrollement_date FROM students
WHERE email LIKE '%.com'  
AND enrollement_date > DATE'2024-01-01';
comment: A4 here was to select first name and enrollment date of the student whose email domain ends with '.com' has enrolled after 01-01-2024
Section B: Aggregation and Grouping (20 pts)
/*B1*/
SELECT department,ROUND(AVG(salary),2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary desc;
comment: B1 here was to select the department and their average salary from the employee table where the salary must be rounded by 2 and grouped by their department and where the average salary must be ordered in descending order
/*B2*/
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
comment: B2 is to count the number of course and their enrollment, left join will be used inorder to ensure that that the course with zero enrollment are displayed
and count will be used to display the the number of enrollment each course has, which will be grouped by the number of course_id available and ordered from the course which have high to low enrollment
/*B3*/
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;
comment:B3: List only courses with more than 5 enrollments, where group by creates one group per course 
and having filters the group after counting theit enrollement records.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0;
comment: B4 we have to select student's name and their average score, AVG will be used for average score where the null scores will be ignored and join the student id with with their enrollment score
 while HAVING ensures that the student has at least one enrollment with a non-NULL score
/*B5*/
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       AVG(gpa) AS average_gpa
FROM students;
comment: B5 here is to display highest gpa by using MAX,lowest gpa by using MIN and average gpa by using AVG and eacg displayed in its own column
Section C: Joins 
/*C1*/
SELECT s.first_name || ' ' || s.last_name AS full_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
    ON s.student_id = e.student_id
INNER JOIN courses c
    ON e.course_id = c.course_id;
comment: here is to select all dispaly student full name from student table and course name from courses table and grade from enrollment tabl
by using inner join to join the full names  and courses with grades in the enrollment table.
 /*C2*/
    SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
    ON c.department = d.department_name;
comment:C2  to list the course and their department budget offering that course , join is to to keep the course even if 
there is no matching department
 /*C3*/
    SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m
    ON e.manager_id = m.employee_id;
comment: C3 to list each employer with their manager, NVL is used to show that a certain employee has no manager
and on the left join we must join the employee table to itself because manager and employee are found in the same table
 /*C4*/
    SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;
comment: C4 is to list all students with no enrollment so here is to join the student names from student to their enrollment 
record where enrollment is null
/*C5*/
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m
    ON d.manager_id = m.employee_id
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY d.department_name,
         m.first_name,
         m.last_name
ORDER BY d.department_name;
comment: to list the department with their managers and the number of emoployees in each department 
and left join keeps departments even when they have no employees and joins the departmrnt table to the employee table 
Section D: Subqueries
/*D1*/
SELECT s.first_name || ' ' || s.last_name AS full_name
FROM students s
WHERE s.student_id IN (
    SELECT e.student_id
    FROM enrollments e
    WHERE e.course_id = (
        SELECT c.course_id
        FROM courses c
        WHERE c.course_code = 'CS202'
    )
);
comment: D1 to find number of students enrolled in pl/sql programming and the subquery first finds the course_id 
for course code CS202 and The outer query then finds students whose IDs appear in the enrollments for that course
/*D2*/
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
comment:D2 to find courses whose average enrollment score is above the overall and average score across all enrollments and 
The correlated subquery calculates the average score for the current course while the second subquery calculates the overall average score.

/*D3*/
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.salary,
       e.department
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);
comment:D3 is to list employee(s) with the highest salary in their own department, here we are to find the highest salary in one table which is employee
so we use e2 instead of e only and the correlated subquery finds the maximum salary within the current employee's department. 
/*D4*/
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollements
);
comment:D4 to list courses that never had an enrollment first query to selectcourse and second query to course that does not appear in enrollement
Section E: Data Definition & Manipulation 
/*E1*/
ALTER TABLE students
ADD advisor_id NUMBER;

ALTER TABLE students
ADD CONSTRAINT fk_students_advisor
FOREIGN KEY (advisor_id)
REFERENCES employees(employee_id);
comment: E1 is to add anew column called advisor_id in the student table referencing the employee_id column in employees.
/*E2*/
UPDATE employees
SET salary = (salary * 5/100)+ salary
WHERE department = 'Engineering';
comment:E2 is to increase salary of the employees 5% so we update and we set genaral formular to update through
/*E3*/
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
comment we first select to make sure we have enrollment with status 'active, grade 'c' and score < 73 and after we delete
 /*E4*/
  CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollement_date
FROM students
WHERE gpa >= 3.7;
SELECT *
FROM honor_roll
ORDER BY gpa DESC;
comment: E4 is to first Create a view called honor_roll that shows the full name, GPA, and enrollment date of 
every student with a GPA of 3.7 or above and display the honor roll with the highest GPA first.
Section F: Bonus
/*F — Bonus*/
SELECT first_name || ' ' || last_name AS full_name,
       enrollement_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollement_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students;
comment: f is to Rank students by gpa within their enrollment-date cohort and Partition BY enrollment_date creates a separate ranking for each
different enrollment date, while Rankorders students by GPA from highest to lowest within each cohort.


 

