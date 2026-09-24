### 24803_UTAMURIZA_Uwase_Sandrine_Assignment1.pdf 

### Description

This assignment contains SQL queries covering filtering, sorting,
expressions, aggregation, joins, subqueries, DDL, DML, and window functions.

The queries were written and tested using Oracle SQL Developer.

### Prerequisites

Before running the SQL queries, make sure you have:

Before running the SQL queries, i must have:
1. Oracle Database installed and running.
2. Oracle SQL Developer installed.
3. Access to the database schema provided for this assignment.
@@ -35,37 +31,27 @@ Before running the SQL queries, make sure you have:
   - ENROLLMENTS

### How to Run the SQL Queries

Follow these steps to run the queries:
Steps to follow when running the queries:

### Step 1: Open Oracle SQL Developer

Open Oracle SQL Developer on your computer.

Open Oracle SQL Developer on the computer.
### Step 2: Connect to the Database

Connect using the database credentials provided for the assignment.

Select the appropriate Oracle connection and enter:

- Username: `lecturer`
- Password: `YOUR_PASSWORD`
- Password: `Sand@1`
- Host: `localhost`
- Port: `1521`
- Service Name: `XEPDB1`

Then click **Connect**.

### Step 3: Verify the Database Tables

After connecting, open a SQL Worksheet and run:
After connecting,  we open a SQL Worksheet and run:
sql
- SELECT table_name
FROM user_tables
ORDER BY table_name;

## 2. Project Overview and Summary

This repository contains the solution for Assignment 1: SQL Mastery. The objective of this assignment is to demonstrate proficiency in core SQL concepts using set-based operations before advancing into PL/SQL programming constructs (such as procedures, triggers, and cursors). 

/* ===================================================================
   INSY 8311 - Database Development with PL/SQL
   Assignment 1: SQL Mastery
   Student: Utamuriza Uwase Sandrine (24803)
   Branch:  24803_sandrine_uwase_assignment1
   ===================================================================
   NOTE ON SCHEMA ASSUMPTIONS:
   This file assumes the following column names from the install/config
   guide schema. Before running, check them against your own XEPDB1
   schema (DESC STUDENTS; DESC COURSES; DESC ENROLLMENTS; DESC EMPLOYEES;
   DESC DEPARTMENTS;) and rename anywhere they differ.

   STUDENTS(student_id, first_name, last_name, email, gpa,
            enrollment_date, advisor_id)
   COURSES(course_id, course_code, course_name, department, credits,
           instructor)
   ENROLLMENTS(enrollment_id, student_id, course_id, enrollment_date,
               score, grade, status)
   EMPLOYEES(employee_id, first_name, last_name, salary, department,
             manager_id)
   DEPARTMENTS(department_id, department_name, manager_id, budget)
   =================================================================== */


/* ===================================================================
   SECTION A: Filtering, Sorting, and Expressions
   =================================================================== */

-- A1: Students with GPA >= 3.5, highest to lowest GPA.
-- Simple WHERE filter + ORDER BY DESC.
SELECT first_name,
       last_name,
       email,
       gpa
FROM   students
WHERE  gpa >= 3.5
ORDER  BY gpa DESC;


-- A2: Computer Science courses worth 4 credits.
-- Filter on department and credits together.
SELECT course_name,
       course_code,
       instructor
FROM   courses
WHERE  department = 'Computer Science'
AND    credits = 4;


-- A3: CASE expression to bucket students into a standing category.
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE
           WHEN gpa >= 3.7            THEN 'Honors'
           WHEN gpa >= 3.0 AND gpa < 3.7 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM   students
ORDER  BY gpa DESC;


-- A4: Students with an email.com address who enrolled on/after 1-JAN-2024.
-- Uses STUDENTS.enrollment_date as instructed, not ENROLLMENTS.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM   students
WHERE  email LIKE '%@email.com'
AND    enrollment_date >= DATE '2024-01-01'
ORDER  BY enrollment_date;


/* ===================================================================
   SECTION B: Aggregation and Grouping
   =================================================================== */

-- B1: Average salary per department, rounded to 2 decimals, highest first.
SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS avg_salary
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP  BY d.department_name
ORDER  BY avg_salary DESC;


-- B2: Enrollment count per course, including courses with zero enrollments.
-- LEFT JOIN from COURSES keeps courses that have no matching ENROLLMENTS rows.
SELECT c.course_name,
       COUNT(en.enrollment_id) AS enrollment_count
FROM   courses c
LEFT JOIN enrollments en ON en.course_id = c.course_id
GROUP  BY c.course_name
ORDER  BY enrollment_count DESC;


-- B3: Courses with more than 5 enrollments (HAVING filters the aggregate).
SELECT c.course_name,
       COUNT(en.enrollment_id) AS enrollment_count
FROM   courses c
JOIN   enrollments en ON en.course_id = c.course_id
GROUP  BY c.course_name
HAVING COUNT(en.enrollment_id) > 5
ORDER  BY enrollment_count DESC;


-- B4: Average score per student, only for students with >=1 non-NULL score.
-- Filtering on non-NULL scores happens before aggregation via the JOIN
-- condition + WHERE, and HAVING guards against an all-NULL group.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(en.score), 1) AS avg_score
FROM   students s
JOIN   enrollments en ON en.student_id = s.student_id
WHERE  en.score IS NOT NULL
GROUP  BY s.first_name || ' ' || s.last_name
HAVING COUNT(en.score) >= 1;


-- B5: Highest, lowest, and average GPA across all students in one row.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM   students;


/* ===================================================================
   SECTION C: Joins
   =================================================================== */

-- C1: Every enrollment - student name, course name, grade (inner join x3).
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       en.grade
FROM   enrollments en
JOIN   students s ON s.student_id = en.student_id
JOIN   courses  c ON c.course_id  = en.course_id;


-- C2: Every course with its department's budget.
-- LEFT JOIN so courses survive even if no department budget row matches.
SELECT c.course_name,
       d.budget AS department_budget
FROM   courses c
LEFT JOIN departments d ON d.department_name = c.department;


-- C3: Self-join on EMPLOYEES - employee name next to manager name.
SELECT emp.first_name || ' ' || emp.last_name AS employee_name,
       NVL(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name
FROM   employees emp
LEFT JOIN employees mgr ON mgr.employee_id = emp.manager_id;


-- C4: Students with no enrollments at all (LEFT JOIN + NULL filter, no subquery).
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM   students s
LEFT JOIN enrollments en ON en.student_id = s.student_id
WHERE  en.enrollment_id IS NULL;


-- C5: Each department with its manager's name and employee headcount.
-- Two joins: DEPARTMENTS -> EMPLOYEES for the manager, and a grouped
-- count of EMPLOYEES per department name.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM   departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP  BY d.department_name,
          NVL(m.first_name || ' ' || m.last_name, 'No Manager');


/* ===================================================================
   SECTION D: Subqueries
   =================================================================== */

-- D1: Students enrolled in "PL/SQL Programming" (CS202) via a subquery.
SELECT first_name || ' ' || last_name AS student_name
FROM   students
WHERE  student_id IN (SELECT en.student_id
                       FROM   enrollments en
                       JOIN   courses c ON c.course_id = en.course_id
                       WHERE  c.course_code = 'CS202');


-- D2: Courses whose average enrollment score beats the overall average.
-- Correlated subquery repeats per outer course_id; the inner scalar
-- subquery (no correlation) supplies the single overall average.
SELECT c.course_name
FROM   courses c
WHERE  (SELECT AVG(en.score)
        FROM   enrollments en
        WHERE  en.course_id = c.course_id) >
       (SELECT AVG(score) FROM enrollments);


-- D3: Employee(s) earning the max salary within their own department.
-- Correlated subquery re-evaluates MAX(salary) per outer row's department.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM   employees e
WHERE  e.salary = (SELECT MAX(e2.salary)
                    FROM   employees e2
                    WHERE  e2.department = e.department);


-- D4: Courses that have never had a single enrollment (IN + subquery).
SELECT course_name
FROM   courses
WHERE  course_id NOT IN (SELECT course_id
                          FROM   enrollments
                          WHERE  course_id IS NOT NULL);


/* ===================================================================
   SECTION E: Data Definition & Manipulation
   =================================================================== */

-- E1: Add advisor_id to STUDENTS, referencing EMPLOYEES(employee_id).
ALTER TABLE students
ADD advisor_id NUMBER
    CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);


-- E2: Give every Engineering employee a 5% raise.
UPDATE employees
SET    salary = salary * 1.05
WHERE  department = 'Engineering';


-- E3a: SELECT to confirm which rows the DELETE below will remove.
SELECT *
FROM   enrollments
WHERE  status = 'Active'
AND    grade = 'C'
AND    score < 73;

-- E3b: DELETE the rows confirmed above.
DELETE FROM enrollments
WHERE  status = 'Active'
AND    grade = 'C'
AND    score < 73;


-- E4a: Create the honor_roll view (GPA >= 3.7, ordered by GPA descending).
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM   students
WHERE  gpa >= 3.7
ORDER  BY gpa DESC;

-- E4b: Check the view.
SELECT * FROM honor_roll;


/* ===================================================================
   SECTION F: Bonus
   =================================================================== */

-- F1: Rank students by GPA within their enrollment-date cohort.
-- DENSE_RANK avoids gaps when GPAs tie within the same cohort.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM   students
ORDER  BY enrollment_date, cohort_rank;
