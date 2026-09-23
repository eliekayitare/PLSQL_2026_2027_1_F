SECTION A: Filtering, Sorting, and Expressions
 List first name, last name, email for GPA >= 3.5 ordered by GPA desc
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;
this is the syntax we used to get the firstname, lastname,email of students whose gpa is equal or above 3.5 the order by i used was to help me to order them in a descending order from a person with the highest gpa to the lowest. then FROM located the table we want our information to come from which we specified as students, the WHERE clause also filtered the table to give us information of people who got the gpa that we requested for . an example from my output is: Emma Davis emma.d@email.com
A2 : List 4-credit courses in "Computer Science"
SELECT course_name, course_code, instructor: this specified the columns we need, FROM courses:this is the table we will get the rows from,WHERE department = 'Computer Science': this specifies the department that contains the 4-credits course we need, and lastly AND credits = 4: this specifies that  the course we need has to have 4 credits. an example from my execution:Data Structures	CS301	Dr. Wilson
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE 
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students; here i selectected the columns i wanted and used  || ' ' || to merged them into one and the name the column student_name, the gpa retrieved the gpa from the table , i used case to check sequentially the conditions as mentioned in the syntax and finally end as to name the column standing.
A4 : Filter email domain 'email.com' and enrollment_date >= 01-JAN-2024
SELECT first_name || ' ' || last_name AS student_name, 
       enrollment_date: this selected firstname, lastname merged them and name the column student_name and enrollment_date
FROM students:this specifies the table we are getting what we selected from
WHERE email LIKE '%@email.com' : this filters students who have emails that end with @email.com.
  AND enrollment_date >= TO_DATE('2024-01-01', 'YYYY-MM-DD'): this filters students who enrolled after 2024 january1
ORDER BY enrollment_date ASC;:this sorts the students and orders them in ascending order according to their enrollment_date.
B1: Average salary per department rounded to 2 decimals
SELECT department, 
       ROUND(AVG(salary), 2) AS average_salary: i selected the department and rounded the average by decimal 2 and name the column average_salary,
FROM employees: this specifies the table we are getting the information from
GROUP BY department: filters  by the department 
ORDER BY average_salary DESC;and orders in descending order according to the average_salary. an example from my output is Mathematics	82500
SELECT c.course_name, 
       COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;
This query retrieves a list of all course names alongside their total student enrollment counts, ordered from the highest enrolled course to the lowest. It uses a LEFT JOIN to connect the courses table with the enrollments table so that courses with zero enrolled students are still included in the results, and COUNT(e.course_id) specifically counts non-null enrollment records per course. Finally, GROUP BY c.course_id, c.course_name aggregates the enrollment data for each unique course, while ORDER BY enrollment_count DESC sorts the final list in descending order. example from the output:Data Structures	10
B3: Courses with more than 5 enrollments using HAVING
SELECT c.course_name, 
       COUNT(e.enrollment_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;This query joins the courses and enrollments tables and groups the results by course to calculate total student enrollments. It then uses the HAVING clause to filter out any course with 5 or fewer students, returning only the courses that have strictly more than 5 enrollments.example from output:Introduction to Programming	9
B4 : Average enrollment score per student for non-NULL scores
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;this joins the students and enrollments tables, filters out NULL scores, groups the records by student, calculates and rounds each average score, and returns the full student names with their averages. example from output:Alice Johnson	88.5 
B5 : Highest, lowest, and average GPA across all students
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;This query calculates the maximum, minimum, and overall average GPA from the students table, rounding the average to two decimal places. output:max3.9 min:2.7avg:3.39
C1 : Inner join across students, courses, and enrollments
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses c ON e.course_id = c.course_id;The SELECT clause combines student names into student_name while fetching course_name and grade. The FROM clause identifies enrollments as the primary table for records. The two JOIN clauses link enrollments to students and courses using student_id and course_id. example from output:Alice Johnson	Introduction to Programming	A

JOIN courses c ON e.course_id = c.course_id;

 C2 : Course and department budget using LEFT JOIN
SELECT c.course_name, 
       d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;The SELECT clause grabs course_name and department budget. The FROM clause sets courses as the primary table. The LEFT JOIN links departments on matching names, keeping every course even without a budget entry.example from the output:Data Structures	750000
C3 : Self-join on EMPLOYEES for Manager names
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;The SELECT clause gets employee_name and formats their manager_name (or 'No Manager'). The FROM clause sets employees as the main list of workers. The LEFT JOIN links the table to itself on manager_id = employee_id, keeping employees who have no manager. exaample from output:Tom Engineer	John Manager
C4 : Students with no enrollments using JOIN (no subqueries)
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;The SELECT clause combines student names into student_name. The FROM and LEFT JOIN clauses connect students with enrollments. The WHERE clause filters for null enrollment IDs, keeping only students who have no enrollment records. output:Ron Parker
Xander Morris
C5 : Department details: Manager name & employee count
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;
The SELECT clause retrieves department names, manager names, and employee counts. The FROM and LEFT JOIN clauses connect departments to employees twice (once for managers, once for staff). The GROUP BY clause aggregates the results by department. example from output:Computer Science	John Manager	16
D1 : Students in CS202 using subquery
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id = (SELECT course_id FROM courses WHERE course_code = 'CS202')
);This query finds and displays the full names of all students enrolled in the course 'CS202'.It works from the inside out: it gets the course_id for 'CS202', collects all student_ids enrolled in that course, and then retrieves the matching student names. in my tables there were no students.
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
);This query lists the names of all courses where the average score of studentss higher than the overall average score across all courses combined. It compares a correlated subquery that calculates the score for each specific course with a second subquery that calculates the global average score, for all enrollments. an example from my output:Database Management Systems
D3 : Highest paid employee per department using correlated subquery
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(salary)
    FROM employees
    WHERE department = e.department
);This query pulls the earner or top earners if the salaries are tied, for each department.For each employee the subquery figures out the salary, in that employees department and then returns the employees details only if the employees salary equals that highest amount. an example from my output is Chris Analyst	Business	68000
 D4 : Unenrolled courses using NOT IN with subquery
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);I observe that query lists all courses that have zero student enrollments.I note that query excludes any course_id found in the enrollments table from the list of courses. and there are zero courses .

E1 : Add advisor_id column referencing employees
ALTER TABLE students
ADD (
    advisor_id NUMBER,
    CONSTRAINT fk_students_advisor FOREIGN KEY (advisor_id) REFERENCES employees(employee_id)
);I added a new column (advisor_id) and set up a foreign key constraint linking students to their advisor in the employees table.
E2  5% Salary raise for Engineering department
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';This query gives a 5% raise to all employees, in the Engineering department.It selects every row where department is 'Engineering'. Updates the salary value by multiplying it by 1.05. the 1.05 gives actually 105% the amount + the 5% from my output 6 rows were updated.
E3 : Verification SELECT followed by DELETE
SELECT * 
FROM enrollments 
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;
  DELETE FROM enrollments 
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73; The first query shows you which records will be affected and the second query removes them.These two steps work together to safely locate and delete every student enrollment that has a C grade and a score that is, below seventy-three. Running the SELECT first is a safety step; it lets you double‑check that you are not deleting the wrong data. and the output was that 5 rows were deleted
E4
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;


SELECT * FROM honor_roll;
The query creates a custom filter. Saves it as a virtual table called honor_roll. This virtual table shows student names, GPAs and enrollment dates for any student who has a GPA of 3.7 or higher. The data is arranged from GPA to lowest GPA. When you run the query SELECT * FROM honor_roll; you can quickly see those students without having to type the filter conditions again each time. The virtual table called honor_roll is useful, for viewing those students without retyping the filter conditions every time.

F1 : Rank students by GPA within their enrollment date cohort
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;This query ranks students by their GPA from highest to lowest. The query resets the rank, for each group of students enrolled on the date.The query uses DENSE_RANK() with PARTITION BY enrollment_date. This allows students sharing an enrollment date to be compared against each other. The query gives tied GPAs the rank and there are no skipped numbers.










