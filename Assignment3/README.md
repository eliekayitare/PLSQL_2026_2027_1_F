# The README Report for Assignment 3

## Directory
### Branch name: 29729_29736_assignment3
### Students: - Sharangabo Marvin Joseph-29729 & Tuyumvire Elissa-29736
### Folder: Assignment3
### files:  29729_29736_assignment3.sql,  29729_29736_assignment3.pdf and README.md

## Overview of the assignment and Repository Setup

This repository contains the solution code for Assignment 3 covering:  ***implicit cursors and their attributes, explicit cursors (DECLARE, OPEN, FETCH, CLOSE), 
%ROWTYPE records, cursor FOR loops, cursors with parameters, cursor variables (REF 
CURSOR / SYS_REFCURSOR) and FOR UPDATE with WHERE CURRENT OF.***

## Steps to execute scripts 
***1.*** Open your SQL Development Environment: Launch Oracle SQL Developer with the Oracle extension connected as the lecturer user to your XEPDB1 pluggable database.

***2.*** Enable Server Output: Before executing any PL/SQL blocks or anonymous blocks, ensure server output is turned on (***SET SERVEROUTPUT ON***) to view DBMS_OUTPUT.PUT_LINE results.

***3.*** Verify database schema: Ensure your database schema contains the standard install data (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments).

***4.*** Execute Blocks Individually: Run the script blocks section by section (Sections A through G). Note that blocks modifying data (Tasks B1, B2, and F1) include explicit ROLLBACK statements to maintain identical lab states for subsequent tests.

## TASKS
### SECTION A: SQL and PL/SQL fundamentals

For this section we used Plain SQL query listing every student with at least one graded enrollment,Filters for average score >= 85, ranks them using RANK(), and orders by rank.

### Question: Why this approach runs one query per course
***Answer:*** The numeric `FOR loop` iterates through course IDs from 101 to 115. Inside each iteration, the block executes a `SELECT INTO` query to retrieve course details and a separate aggregate query (`SELECT COUNT(*)`) to calculate enrollment numbers. Because PL/SQL executes SQL statements individually per loop iteration, this creates frequent context switches between the PL/SQL engine and the SQL engine, resulting in up to 30 separate context switches and round-trips.

***More efficient cursor alternative from this assignment:*** A Cursor FOR Loop or an explicit cursor joined with aggregation would accomplish this work more efficiently.

### SECTION B: Implicit Cursors 
We uesd `SQL%FOUND`, `SQL%ROWCOUNT`, and `SQL%NOTFOUND` attributes to evaluate DML execution outcomes on enrollments, concluding with safe `ROLLBACK` statements.

### SECTION C: Explicit Cursors & Attributes 
We implements explicit cursor declaration, `%ROWTYPE` record fetching via `OPEN-FETCH-CLOSE` loops, and examines cursor attributes (`%ISOPEN`, `%ROWCOUNT`).

### SECTION D: Cursor FOR Loops & Parameters 
Demonstrates parameterized cursors (p_course_id, p_department, p_min_salary) to generate course rosters and department salary comparison reports.

### SECTION E: Cursor Variables 
We implements dynamic report generation using a `SYS_REFCURSOR` variable (`HONOURS`, `PROBATION`, `NEW_INTAKE`) processed through a common fetch loop.

### SECTION F: FOR UPDATE & WHERE CURRENT OF
Applies a targeted grade curve to Introduction to Programming (Course 101) using exclusive row locking (`FOR UPDATE OF score`, `grade`) and `WHERE CURRENT OF c_curve` updates.

### SECTION G: Combined Challenge
Combines an outer explicit cursor for Computer Science courses with an inner parameterized cursor for enrollments to produce a comprehensive course performance report with statistical metrics and custom `CASE` labels (`Strong`, `Satisfactory`, `Needs Attention`).


## Lessons Learnt
***1.*** Multi-row processing where thus previously we are using single row queries but up to now we use implicit and explicit cursors for processing many rows

***2.*** We have mastered explicit cursors workflow

***3.*** Protecting data integrity during modifications using `FOR UPDATE clauses` paired with `WHERE CURRENT OF`


## Challenges faced
***1.*** Ensuring that every opened explicit cursor is programmatically closed, including handling cleanup inside the `EXCEPTION` section if an error occurs.

***2.*** Remembering to end data-modifying blocks with a `ROLLBACK` statement to preserve identical lab setup data for other task.

***3.*** Managing complex nested cursor interactions and computing all aggregate metrics dynamically without hardcoding or external queries

