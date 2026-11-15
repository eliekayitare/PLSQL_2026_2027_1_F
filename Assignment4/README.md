# AUCA REGISTRAR MODULE
## Assignment 4 – PL/SQL Project

**Student Name:** Mugisha Uwase Talia  
**Student ID:** 29211  
**Course:** Database Programming (PL/SQL)  
**Database:** Oracle Database – XEPDB1  
**Project:** Registrar Module

---

## 1. Project Overview

The AUCA Registrar Module is a database application developed using Oracle SQL and PL/SQL. The main purpose of this project is to improve how the Registrar's Office manages student enrollment, academic scores, GPA calculations and registration records.

Previously, registration information was managed through manually executed SQL statements. This could result in duplicate enrollments, exceeding course capacity, incorrect scores and missing records of database changes.

This project introduces stored functions and procedures that enforce university business rules and record important activities in a central logging table.

## 2. Project Objectives

The main objectives are:

- Create a centralized registration logging system.
- Prevent inactive students from enrolling in courses.
- Prevent duplicate student enrollments.
- Enforce course capacity restrictions.
- Apply GPA requirements for 500-level courses.
- Validate and round student scores.
- Automatically calculate letter grades.
- Recalculate student GPAs.
- Generate department and course reports.
- Maintain transaction control through the calling program.

## 3. Project Organization

The Assignment4 folder contains five SQL scripts.

### 01_setup_and_baseline.sql

This script creates the `REGISTRAR_LOG` table and `REGISTRAR_LOG_SEQ` sequence.

It also contains three baseline SQL queries:

1. Capacity overview.
2. GPA check.
3. Students waiting for grades.

### 02_functions.sql

This script contains five helper functions:

- `fn_letter_grade`: Converts numerical scores into letter grades.
- `fn_student_name`: Returns the full name of a student.
- `fn_seats_left`: Calculates available course seats.
- `fn_student_average`: Calculates the average of graded scores.
- `fn_can_enroll`: Checks whether a student satisfies enrollment requirements.

### 03_procedures.sql

This script contains five core procedures:

- `pr_log_action`: Records Registrar Module activities.
- `pr_round_score`: Rounds scores to the nearest 0.5.
- `pr_enroll_student`: Processes student enrollment requests.
- `pr_record_score`: Records and validates student scores.
- `pr_recalculate_gpa`: Calculates and updates student GPA.

### 04_batch_and_reports.sql

This script contains:

- `pr_recalculate_all_gpas`: Processes GPA calculations for multiple Active students.
- `pr_course_report`: Generates course and department reports using explicit and parameterized cursors.

### 05_registration_day_test.sql

This script performs the final integration test.

It simulates enrollment requests, records scores, recalculates GPAs, generates reports, checks logging records, verifies database objects and rolls back the test transaction.

## 4. Business Rules Implemented

The module is designed to enforce the following rules:

| Rule | Description |
|---|---|
| R1 | Only Active students may enroll. |
| R2 | Duplicate enrollments are not allowed. |
| R3 | Course capacity cannot be exceeded. |
| R4 | 500-level courses require a GPA of at least 3.0. |
| R5 | Scores must be between 0 and 100 and rounded to the nearest 0.5. |
| R6 | Letter grades are determined by the student's score. |
| R7 | GPA is calculated from graded scores divided by 25, rounded to two decimal places and capped at 4.00. |
| R8 | Important actions are recorded in REGISTRAR_LOG. |
| R9 | Functions and procedures do not perform COMMIT or ROLLBACK. |

## 5. Design Decisions

### Use of VARCHAR2 Instead of BOOLEAN

The `fn_can_enroll` function returns VARCHAR2 instead of BOOLEAN because the function needs to be called directly from SQL statements.

VARCHAR2 allows the function to return meaningful messages such as `OK`, `COURSE FULL`, `STUDENT NOT ACTIVE` and `GPA TOO LOW`.

A PL/SQL BOOLEAN cannot be used directly as a regular SQL SELECT result in the Oracle environment targeted by this assignment.

### Parameter Modes

The project uses three parameter modes:

- IN: Passes information into a function or procedure.
- OUT: Returns a result from a procedure.
- IN OUT: Allows a procedure to receive a value, modify it and return the updated value.

For example, `pr_round_score` uses IN OUT because it receives a score and returns the rounded score.

### Default Parameters

Default parameters make procedures easier to call when certain information is optional.

For example, `pr_course_report` uses a default NULL department parameter to generate reports for all departments.

### Positional and Named Notation

Positional notation passes parameters according to their declared order.

Named notation identifies parameters using their parameter names. It makes procedure calls easier to understand and supports optional parameters.

### Centralized Logging

The `pr_log_action` procedure provides one central method for recording Registrar Module activities.

This avoids repeating INSERT statements in every procedure and helps maintain consistent logging.

## 6. Testing and Verification

The project includes testing at every implementation phase.

The testing process covers:

- Creating and verifying the logging table and sequence.
- Executing all five helper functions inside SQL SELECT statements.
- Testing score rounding.
- Testing successful and rejected enrollment requests.
- Testing valid and invalid scores.
- Testing GPA recalculation.
- Testing batch GPA processing.
- Generating department course reports.
- Running the Registration Day integration test.
- Checking database object compilation status.
- Verifying transaction rollback.

**Actual testing results:** To be completed using the outputs from my Oracle XEPDB1 database.

## 7. Lessons Learned

Through this project, I developed a better understanding of Oracle PL/SQL and database application development.

The main lessons include:

1. How to create and use stored functions and procedures.
2. How to work with IN, OUT and IN OUT parameters.
3. How to use default parameters and different parameter-passing notations.
4. How to implement conditional statements using IF and CASE.
5. How to use explicit cursors, cursor FOR loops and parameterized cursors.
6. How to handle database exceptions.
7. How to use sequences for generating unique identifiers.
8. How to maintain database activity logs.
9. How to manage transactions using COMMIT and ROLLBACK from the calling program.
10. How to test and verify database objects.

## 8. Challenges Faced

During implementation, the main areas requiring attention included:

- Understanding the relationships between database tables.
- Ensuring that enrollment validation follows the required order of business rules.
- Handling invalid student IDs and course IDs.
- Correctly implementing score validation and rounding.
- Recalculating GPA without changing it when no graded courses exist.
- Using explicit and parameterized cursors correctly.
- Ensuring that all database changes are recorded in the logging table.
- Managing transactions so that the integration test can be repeated.

The specific errors encountered and their solutions will be documented based on my actual implementation and testing experience.

## 9. Conclusion

The AUCA Registrar Module demonstrates how Oracle SQL and PL/SQL can be used to develop a database application that automates student registration, score management, GPA calculations and activity logging.

The project combines stored functions, procedures, cursors, conditional statements and transaction management to enforce university business rules.

The final integration test is intended to demonstrate that the module works correctly and that database changes can be rolled back when required.

---

**Prepared by:** Mugisha Uwase Talia  
**Student ID:** 29211  
**Project:** AUCA Registrar Module – Assignment 4