# Assignment 2 Review
***Names: Elissa Tuyumvire***

***Student ID: 29736***

***Group: F***

***Branch name: 29736_E Elissa_Tuyumvire_Assignment2***


## Directory Structure
Assignment2/

29736_Elissa_Tuyumvire_Assignment2.sql

29736_Elissa_Tuyumvire_Assignment2.pdf

README.md


## Introduction and Environment

Oracle SQL Developer connected to the local XEPDB1 pluggable database instance as the lecturer user.

Built and tested against the required core tables: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS.


### Purpose of these queries and PL/SQL blocks
Designed to demonstrate thorough command of core set-based SQL recap and PL/SQL programming blocks.

### Completed Tasks

## SECTION A: SQL Recap

This section emphasizes on the sql recap to the core basics of ***PL/SQL programming blocks*** using select, joins, sum, count, round, group by and having. 

* **Task A1(a):** Computed a comprehensive department summary report showing department name, location, employee count, total salary bill, rounded average salary, and course count. Utilized a `LEFT JOIN` for employees and a correlated subquery for courses to ensure departments with zero employees or courses are still represented with `0`, ordering the final output by total salary bill descending.
* **Task A1(b):** Applied `GROUP BY` and `HAVING` clauses to isolate departments where the total salary bill exceeds their allocated budget, calculating the specific over-budget variance.


### Section B: Variables, %TYPE, %ROWTYPE, and DBMS_OUTPUT
* **Task B1:** Declared and initialized scalar variables (`VARCHAR2`, `NUMBER`, `DATE`, `BOOLEAN`), handling boolean-to-text string conversion for `DBMS_OUTPUT.PUT_LINE` formatting.
* **Task B2:** Used `SELECT INTO` and variables anchored with `%TYPE` to query course details for `course_id 110` (Machine Learning) and conditionally flag limited seating capacity ($\le 25$ seats).
* **Task B3:** Declared an anchor variable of type `employees%ROWTYPE` to fetch the complete record for `employee_id 22` (Amy), extracting the hire year and computing complete years of service using `MONTHS_BETWEEN` and `TRUNC`.

### Section C: IF/ELSIF/ELSE Conditions
* **Task C1:** Evaluated `employee_id 1` (John Manager) using an `IF/ELSIF/ELSE` decision structure based on commission status and salary thresholds, calculating total potential earnings with `NVL`.
* **Task C2:** Queried enrollment counts for `course_id 103` (PL/SQL Programming) and evaluated capacity thresholds ($50\%$, $80\%$, $100\%$) to categorize course availability status.
* **Task C3:** Computed the precise age of `student_id 1020` (Tom Clark) in whole years using `MONTHS_BETWEEN` and classified his demographic tier alongside a separate cohort enrollment year check.

### Section D: CASE Statements and Expressions
* **Task D1:** Implemented a searched `CASE` statement to convert numeric scores into letter grades for `enrollment_id 5`, comparing computed grades against stored values to verify exact matches.
* **Task D2:** Used a simple `CASE` on department names to assign facility building codes and a `CASE` expression to categorize department budget health.
* **Task D3:** Executed a searched `CASE` on job titles to assign academic/administrative ranks for `employee_id 14` (Nina), using subsequent `IF` logic to determine promotion eligibility.

### Section E: Loops 
* **Task E1:** Built a basic `LOOP ... EXIT WHEN` structure to accumulate course credits starting from `course_id 101` until reaching or exceeding 15 credits, computing final totals and average costs per credit.
* **Task E2:** Deployed a `WHILE` loop (via an explicit cursor) over the Computer Science department employees to aggregate salary metrics, track high/low earners, and identify the highest-paid employee matching the layout of Task A1(a).
* **Task E3:** Utilized a numeric `FOR` loop across student IDs `1001` to `1010` to fetch GPA metrics, compute performance honors via `CASE` (Summa Cum Laude down to Probation), evaluate course loads, and print summary distribution totals.

### Section F: Combined Challenge 
* **Task F:** Authored a comprehensive single anonymous block for `employee_id 5` (Tom Engineer) incorporating row types, service longevity classification (`IF/ELSIF`), pay grade assignment via `CASE`, salary raise recommendations based on tenure rules, and departmental peer comparisons using a `FOR` loop, formatted with thousands separators (`TO_CHAR`).

### Section G: SQL Comparison 
* **Task G:** Provided a set-based plain SQL query that yields identical aggregate figures to the E2 procedural report for Computer Science, facilitating a comparative evaluation between set-based SQL and procedural PL/SQL approaches.

---

##  Answers to Analytical Questions

### Why Joining EMPLOYEES and COURSES to DEPARTMENTS in a Single Query Fails

 explain in two or three sentences why joining EMPLOYEES and COURSES to DEPARTMENTS in the same query would give wrong counts.

### Answer:
It is because SQL creates a Cartesian product (multiplication) of rows between employees and courses for that department. For example, if a department has 5 employees and 4 courses, the `join` would produce 20 rows, causing `COUNT()`aggregate functions to heavily inflate the numbers. Using a `LEFT JOIN` for employees and a correlated subquery for the course `count` avoids this fan-out issue.

### An approach on plain SQL and PL/SQL
* **Plain SQL Approach:** It is highly efficient, optimized by the database engine, and executes as a single set-based operation without procedural overhead. It is ideal for high-performance reporting dashboards, aggregations, and large-scale data retrieval.
* **PL/SQL Approach:** It is necessary when executing complex sequential business logic, row-by-row iteration, iterative logging, error handling, or multi-step transactional updates. In professional practice, plain SQL is preferred for direct data reporting, whereas PL/SQL is utilized for procedural data manipulation and business rules.

---

##  Challenges Faced & Lessons Learned
* **Challenges Encountered:** Managing variable scoping inside iterative loops and ensuring strict data type compatibility when using `%TYPE` and `%ROWTYPE` attributes required careful debugging. Handling potential `NO_DATA_FOUND` exceptions during sequential student and course ID iteration also required robust exception blocks.
* **Lessons Learned:** Gained a deep understanding of procedural control flow in Oracle, mastering how to bridge set-based SQL queries with local PL/SQL variables, format outputs cleanly using `DBMS_OUTPUT.PUT_LINE`, and construct modular, production-ready blocks that comply with academic integrity and version control standards.