# Assignment 1 – SQL Mastery

**Student ID:** 20251SEN476
**Course:** INSY 8311 – Database Development with PL/SQL
**Database:** Oracle Database 21c XE
**Pluggable Database:** XEPDB1

## 1. Introduction

This assignment demonstrates my practical understanding of core SQL concepts before progressing into PL/SQL.

The assignment was completed using the database schema provided for the course, which contains the following main tables:

* `STUDENTS`
* `COURSES`
* `ENROLLMENTS`
* `EMPLOYEES`
* `DEPARTMENTS`

All SQL statements were tested against my Oracle database in the `XEPDB1` environment.

## 2. Repository and Folder Structure

The required structure is one dedicated assignment folder inside the assignment branch:

```text
student_id_firstname_lastname_assignment1/
│
└── Assignment1/
    │
    ├── student_id_firstname_lastname_assignment1.sql
    ├── README.md
    └── student_id_firstname_lastname_assignment1.pdf
```

## 2. SQL Approach

The assignment was solved using plain SQL as required.

The main SQL concepts used include:

* Filtering and sorting
* `CASE` expressions
* Aggregate functions
* `GROUP BY`
* `HAVING`
* Inner and outer joins
* Self-joins
* Subqueries
* Correlated subqueries
* `IN` and `NOT IN`
* `ALTER TABLE`
* `UPDATE`
* `DELETE`
* Foreign-key constraints
* Views
* Window functions

For each task, I first identified the required tables and columns, then selected the SQL technique specified by the question. The query was executed against the database and the returned result was checked.

## 3. Work by Section

### Section A – Filtering, Sorting and Expressions

This section focused on filtering records, sorting results, working with dates and email conditions, and using `CASE` expressions.

### Section B – Aggregation and Grouping

This section focused on aggregate functions such as `AVG()`, `COUNT()`, `MAX()`, and `MIN()`, together with `GROUP BY`, `HAVING`, and sorting.

### Section C – Joins

This section focused on combining related data using inner joins, left joins, and self-joins.

### Section D – Subqueries

This section focused on subqueries, correlated subqueries, and the use of `IN`/`NOT IN`.

### Section E – Data Definition and Manipulation

This section involved modifying the database structure and data using `ALTER TABLE`, `UPDATE`, and `DELETE`, as well as creating and testing a view.

### Section F – Bonus

The bonus task focused on using a window function to rank students by GPA within their enrollment-date cohort.

## 5. Testing and Verification

I tested the SQL statements against my Oracle database in `XEPDB1`.

For each task, I:

1. Identified the required tables and columns.
2. Selected the SQL technique required by the question.
3. Wrote the SQL statement.
4. Executed the statement in the database.
5. Checked the returned result.
6. Corrected the query when necessary.
7. Saved the final tested query in the SQL file.

For data modification tasks, I checked the affected records before making the required changes. In particular, for the `DELETE` task, I first executed the equivalent `SELECT` statement to confirm the records that would be affected.

## 6. Assignment Files

The `Assignment1` folder contains three main files:

### SQL File

Contains all SQL statements used to solve the assignment. Each query is preceded by a comment explaining its purpose and the SQL approach used.

### README
Contains structure and how I managed to do assignment.

### PDF Report

Contains the detailed report for each task, including:

* Question
* Approach used
* SQL query
* Screenshot of the executed result
* Brief explanation of the result
