# Assignment 2: Core PL/SQL (INSY 8311)

Student: Nadia Niyompano
Student ID: 29124
Branch: '29124_Nadia_Niyompano_assignment2'
Course: INSY 8311 – Database Development with PL/SQL
## 1. Environment

1. Oracle XEPDB1 database
2. Database user: lecturer
3. Using Oracle SQL Developer
4. Schema: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS
5. The number of items: 50 students, 15 courses, about 90 enrollments, 40 employees, and 6 departments.

## 2. How to Open and Process the SQL File

1. Go to our class's GitHub page
2. Change directory to branch '29124_Nadia_Niyompano_assignment2'
3. Open the Assignment2 folder
4. Open file named '29124_Nadia_Niyompano_assignment2.sql'.
5. Download/Open this SQL file in Oracle SQL Developer
6. Connect as user 'lecturer' to database XEPDB1
7. Run queries in accordance with their Section and Question numbering
8. See the Results/Output tab in Oracle SQL Developer for the corresponding query result

The given SQL file contains queries for Sections A-G. Each query should have a comment as to which question it answers and what it does.

## 3. Project Description & PL/SQL Usage Description

This assignment covers PL/SQL features such as anonymous blocks, dynamic declaration of variables using %TYPE and %ROWTYPE, SELECT INTO, IF/ELSIF/ELSE, CASE logic, LOOP/WHILE/FOR loops, and reporting.
Key aspects of our solution's architecture:

1. Declaring dynamic variables for portability: To prevent hard-coding column data types for table attributes, we used %TYPE and %ROWTYPE declarations.
2. Using relational join versus procedural loops for data aggregation: For Section A, we implemented a SQL-only solution that uses LEFT JOIN and correlated subqueries to avoid omitting departments with zeroes. For Section G, we contrast procedural loop-based data aggregation with a set-based approach.
3. Implicit and explicit looping with error-handling for cursors: We performed cursor iteration using implicit (FOR..IS) and explicit (OPEN/Loop..CLOSE) looping in order to keep track of aggregated values and implement error-checking.
## 4. SQL Explanations (Task A1 Concept Question)

Why can't we join EMPLOYEES and COURSES tables to DEPARTMENTS and expect accurate results?

When joining two tables (e.g., EMPLOYEES and COURSES) to a third (DEPARTMENTS) in a single query, if we do not perform SUM(), COUNT(), or other aggregate operations on the joined tables, it will cause a Cartesian product at the department level. In other words, if, for example, a department has 5 employees and 4 courses, a join operation would produce $5 \times 4 = 20$ records instead of 5+4=9. Thus, using COUNT() and other summary statistics on such joined tables would give incorrect results. Using a correlated subquery to count courses and a LEFT JOIN to keep track of employees would prevent this issue.
( numbers correspond to the provided course material, with citations numbered sequentially)

## 5. SQL versus PL/SQL Comparison and Contrast (Task G1 Reflective Question)

How does the report in Task E2 (the procedural solution) compare to the one in Task G1 (the pure-SQL solution)?

1. Performance and efficiency: Straightforward SQL (G1) is much more efficient since the query utilizes built-in set-processing capabilities that are inherently optimized in the RDBMS. By contrast, PL/SQL (E2) requires extra processing steps due to looping, implicit context-switching from SQL to PL/SQL, and procedural logic.
2. Maintainability: Simple SQL (G1) is much easier to maintain because it uses built-in SQL features. By comparison, the procedural solution (E2) had to implement custom formatting, logic checking, and string manipulation in PL/SQL. For this reason, E2 becomes harder to maintain as its code grows in length.
3. Practical application: In practice, for routine reporting needs, pure-SQL solutions (G1) are generally preferred due to enhanced performance and support. Procedural approaches (E2) would be used for richer report formatting (e.g., using DBMS_OUTPUT), or for more complex logic that cannot be implemented in straight SQL.

## 6. Difficulties and Lessons Learned
Difficulties:

1. Dealing with null values in calculations: I forgot that commission_pct is a nullable field, so calculations using this field would return null. I resolved this issue by applying NVL() to the commission_pct field.
2. Controlling boolean values (true/false): DBMS_OUTPUT.PUT_LINE does not support native boolean values. I resolved this issue by using a CASE WHEN expression to convert BOOLEAN type to VARCHAR2(Established).
3. Preventing Cartesian expansion when joining tables: When I attempted to summarize course counts and employee counts across departments (in Section A), I saw inflated figures due to tables having different numbers of records. I resolved this issue by using a correlated scalar subquery to count courses per department.

Lessons learned:

1. Using %ROWTYPE helps keep PL/SQL blocks portable if changes are made to the corresponding database table's structure .
2. Applying %TYPE notation helps prevent value truncation and invalid type conversion at run-time .
3. It is critical to use SET SERVEROUTPUT ON when executing PL/SQL blocks in order to see the DBMS_OUTPUT contents.
## 7. Any Testing Done to Confirm Solution Works

1. All tests were executed against the target DBMS (Oracle) as per the project instructions.
2. SET_SERVEROUTPUT ON was used when executing PL/SQL blocks .
3. For example, in Section A1(a), the salaries summed up in the SQL query were cross-checked against the same totals produced in Section E2 Computer Science report to ensure that they matched.
