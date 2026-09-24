# Assignment1
## Names: Niyokwizigirwa Carmel
## ID: 29559
## My Branch name: 29559_Carmel_Niyokwizigirwa_Assignment1

Let me begin with my Submission files check which is below

## 1. Submission Files Check

The following are the files that are inside the Assignment1

### README.md 
### 29559_Carmel_Niyokwizigirwa_Assignment1.sql 
### 29559_Carmel_Niyokwizigirwa_Assignment1.pdf 

### Description

This assignment contains SQL queries covering filtering, sorting,
expressions, aggregation, joins, subqueries, DDL, DML, and window functions.

The queries were written and tested using Oracle SQL Developer.

### Prerequisites

Before running the SQL queries, make sure you have:

1. Oracle Database installed and running.
2. Oracle SQL Developer installed.
3. Access to the database schema provided for this assignment.
4. The required tables loaded into the schema:
   - STUDENTS
   - COURSES
   - DEPARTMENTS
   - EMPLOYEES
   - ENROLLMENTS

### How to Run the SQL Queries

Follow these steps to run the queries:

### Step 1: Open Oracle SQL Developer

Open Oracle SQL Developer on your computer.

### Step 2: Connect to the Database

Connect using the database credentials provided for the assignment.

Select the appropriate Oracle connection and enter:

- Username: `lecturer`
- Password: `YOUR_PASSWORD`
- Host: `localhost`
- Port: `1521`
- Service Name: `XEPDB1`

Then click **Connect**.

### Step 3: Verify the Database Tables

After connecting, open a SQL Worksheet and run:
sql
- SELECT table_name
FROM user_tables
ORDER BY table_name;

## 2. Project Overview and Summary

This repository contains the solution for Assignment 1: SQL Mastery. The objective of this assignment is to demonstrate proficiency in core SQL concepts using set-based operations before advancing into PL/SQL programming constructs (such as procedures, triggers, and cursors). 

### Section A (Filtering, Sorting, and Expressions): 
I practiced WHERE, ORDER BY, CASE conditional expressions, and string/date filters.
### Section B (Aggregation and Grouping): 
I executed multi-row summary queries using GROUP BY, aggregate functions (AVG, COUNT, MAX, MIN), ROUND, and HAVING.

### Section C (Joins):
 I connected relational structures using INNER JOIN, LEFT JOIN, multi-table joins, self-joins, and missing-side anti-joins.

### Section D (Subqueries): 
I crafted nested SQL queries using non-correlated subqueries, correlated subqueries, and set membership checks (IN).

### Section E (Data Definition & Manipulation):
 I modified schema definitions using ALTER TABLE, executing conditional updates (UPDATE), verifying rows prior to deletion (DELETE), and creating database views (CREATE VIEW).

### Section F (Bonus):
These were advanced analytical queries using window functions (RANK() / DENSE_RANK() OVER ()).



  ## 3. Pushing the work
 - git branch
 - git add -A
 - git commit -m " Comment"
 - git push origin 29559_Carmel_Niyokwizigirwa_Assignment1