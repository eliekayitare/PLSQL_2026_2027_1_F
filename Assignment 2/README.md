# Assignment 2: PL/SQL Programming

- **Names:** Nyakare Shania
- **Student ID:** 29700
- **Branch:** 29700_Shania_Nyakare_assignment2
- **Course:** Database Development with PL/SQL

## Overview

The PL/SQL work carried out as part of Assignment 2 is included in this repository, and the SQL file shows how Oracle PL/SQL can be used to write programs that read data, make decisions, repeat tasks and print results.

The assignment covers:

* Variables, %TYPE and %ROWTYPE
* Printing output with DBMS_OUTPUT
* IF / ELSIF / ELSE conditions
* CASE statements and CASE expressions
* Basic LOOP, WHILE loop and FOR loop
* Explicit cursors
* Combining all the concepts in one anonymous block

## Tables Used

The assignment uses these tables:

* STUDENTS
* COURSES
* ENROLLMENTS
* EMPLOYEES
* DEPARTMENTS

## Connecting to the Database

1. Open Oracle SQL Developer or VS Code.
2. Create or select your Oracle database connection.
3. Make sure you are connected to the correct pluggable database and schema.
4. Check that the required tables are available before running the assignment (50 students, 15 courses, 75 enrollments, 40 employees and 6 departments).

## How to Run the SQL File

1. Open 29700_Shania_Nyakare_assignment2.sql
2. Make sure the correct database connection is selected.
3. Run SET SERVEROUTPUT ON; first, otherwise the PL/SQL blocks will not show any output.
4. Run the queries and blocks individually or run the complete script. Each PL/SQL block ends with a forward slash (/).
5. Check the output after each section.

## Files

* 29700_Shania_Nyakare_assignment2.pdf - Complete report with screenshots of the outputs, how each task was solved, the challenges faced and the key takeaways.
* 29700_Shania_Nyakare_assignment2.sql - Complete script containing the solutions for all sections of the assignment, with a comment header on every task.
* readme.md - readme with instructions on how to set up, run, and understand the assignment.

## Testing Process

I tested the queries and blocks in Oracle SQL Developer by running them section by section and checking the results. I also fixed and reran any code that gave errors, and I compared the output of E2 with the Computer Science row of A1(a) and the result of G1.

## Content Breakdown

* **Section A:** SQL recap using LEFT JOIN, a correlated subquery, GROUP BY and HAVING.
* **Section B:** Variables, %TYPE, %ROWTYPE, SELECT INTO and DBMS_OUTPUT.
* **Section C:** IF / ELSIF / ELSE conditions.
* **Section D:** Simple CASE, searched CASE and CASE expressions.
* **Section E:** Basic LOOP, WHILE loop with an explicit cursor, and numeric FOR loop.
* **Section F:** Combined challenge, an employee profile report that uses all the previous concepts.
* **Section G:** A single plain SQL query that returns the same figures as the E2 report.

## A1 Explanation

Joining both EMPLOYEES and COURSES to DEPARTMENTS in one query repeats every employee row once for each course in that department, and every course once for each employee. COUNT and SUM then count the same rows several times (for example 4 employees and 3 courses make 12 rows, and each salary is added 3 times). A correlated subquery counts the courses separately, so the employee figures stay correct.

## Notes

The blocks only read data and print results, so they can be run more than once safely. Task E1 reads courses one by one starting from course_id 101, so it assumes the course IDs have no gaps. The numbers in the output come from the database, so they may differ from the sample layouts in the assignment.