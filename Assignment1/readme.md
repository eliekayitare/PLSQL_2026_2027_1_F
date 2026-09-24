

Assignment 1

Student: Umulisa Rugira Cynthia
Student ID: 29581
Branch:29581_Umulisa_Rugira_Cynthia_Assignment1
Course: Database Development with PL/SQL

Mandatory procedures

Before starting the assignment, I made sure that the required database environment was available and properly configured.

The following were required:

Oracle Database 21c XE installed and running locally
The pluggable database XEPDB1 mounted and accessible
Oracle SQL Developer or VS Code with the Oracle SQL Developer extension
Starter tables created and populated using the script from the course starter PDF

The tables used in the assignment were:

STUDENTS
COURSES
ENROLLMENTS
EMPLOYEES
DEPARTMENTS
Database Connection

I used the following details to connect to the Oracle database:

Field	Value
Host	localhost
Port	1521
Service Name	XEPDB1
Username	lecturer
Password	AUCA2025

I first tested the connection to make sure that the database was accessible before running the SQL queries.

How to Run
Open 29581_Umulisa_Rugira_Cynthia_Assignment1.sql in SQL Developer or VS Code.
Make sure the active connection is connected to XEPDB1 using the lecturer user.
The queries can be executed individually or as a complete script.

In SQL Developer:
Ctrl + Enter runs the current query or selected query.
F5 runs the complete script.
In VS Code, I can right-click the query and select Execute SQL, or use the SQL run button.

Files Included

29581_Umulisa_Rugira_Cynthia_Assignment1.sql – Main SQL script containing the queries for Sections A to F.
29581_Umulisa_Rugira_Cynthia_Assignment1.pdf – PDF submission containing query explanations and output screenshots.
README.md – Contains the setup and instructions for running the assignment.

Sections

Section	Topic
A	Basic SELECT, string concatenation, CASE, WHERE filtering
B	Aggregations such as COUNT, AVG, MIN, MAX, GROUP BY, HAVING
C	Joins such as INNER JOIN, LEFT JOIN, and Self Join
D	Subqueries including single-row, multi-row, and correlated subqueries
E	DDL and DML including ALTER TABLE, UPDATE, DELETE, and CREATE VIEW
F	Window functions using RANK() or DENSE_RANK() OVER
Section A – Basic Queries

In Section A, I worked with basic SQL commands for retrieving and filtering information from the database. I used SELECT, WHERE, ORDER BY, string concatenation, and CASE.

For example:

SELECT first_name || ' ' || last_name AS full_name,
       GPA,
       CASE
           WHEN GPA >= 3.7 THEN 'Honors'
           WHEN GPA >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

The main challenge was combining different conditions correctly, especially when using the CASE statement to classify students based on their GPA.

Section B – Aggregate Functions

Section B focused on analyzing information using aggregate functions. I used COUNT(), AVG(), MIN(), MAX(), and ROUND(), together with GROUP BY and HAVING.

For example:

SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department;

The main challenge was understanding the difference between WHERE and HAVING, especially when filtering calculated or grouped results.

Section C – Joins

In Section C, I worked with relationships between different tables. I used INNER JOIN, LEFT JOIN, and a self join.

For example:

SELECT s.first_name || ' ' || s.last_name AS full_name,
       c.course_name,
       e.grade
FROM students s
INNER JOIN enrollments e
ON s.student_id = e.student_id
INNER JOIN courses c
ON e.course_id = c.course_id;

The main challenge was understanding which tables needed to be connected and which columns should be used in the join conditions.

Section D – Subqueries

Section D introduced subqueries and correlated subqueries. I used queries inside other queries to obtain information needed for the main query.

For example:

SELECT emp.first_name || ' ' || emp.last_name AS employee_name,
       emp.salary
FROM employees emp
WHERE emp.salary = (
    SELECT MAX(ep.salary)
    FROM employees ep
    WHERE ep.department = emp.department
);

The main challenge was understanding how the inner query works together with the outer query, especially when using correlated subqueries.

Section E – DDL and DML

Section E involved changing the database structure and data. I used ALTER TABLE, UPDATE, DELETE, and CREATE VIEW.

For example:

UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

I also used a SELECT statement before the DELETE statement to check which records would be affected.

The main challenge was being careful when modifying existing data. I learned that it is important to check the affected records before running UPDATE or DELETE.

Notes on Section E
E1 – ALTER TABLE: Adds a new column to the STUDENTS table. Running the command again can cause an error because the column already exists.
E2 – UPDATE: Changes employee salaries. Running it more than once will increase the salaries again.
E3 – DELETE: Removes matching enrollment records. If a mistake is made, ROLLBACK; can be used before the changes are committed.
E4 – CREATE VIEW: Creates the honor_roll view. Running the same command again can cause an error if the view already exists.

For these reasons, I ran the Section E statements carefully and checked their effects before continuing.

Section F – Window Functions

Section F focused on window functions. I used DENSE_RANK() together with PARTITION BY to rank students according to their GPA within their enrollment cohort.

For example:

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       GPA,
       DENSE_RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY GPA DESC
       ) AS cohort_rank
FROM students;

The main challenge was understanding how PARTITION BY divides the records into groups and how the ranking is calculated within each group.


Resetting the Database

If I need to return the database to a clean state, I can:

Drop the created view and remove the newly added column, or 
reset the required tables.
Re-run the starter population script from the course PDF.
Re-run 29581_Umulisa_Rugira_Cynthia_Assignment1.sql.

This allows the assignment to be executed again using the original database data.