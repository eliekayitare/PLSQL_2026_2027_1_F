# AUCA Registrar Module

This is my Assignment 4 for **INSY 8311 – Database Development with PL/SQL** at the Adventist University of Central Africa (AUCA).

The project is a simple registrar module built with Oracle SQL and PL/SQL. It contains functions and procedures for checking student enrollment, recording scores, calculating GPA, keeping activity logs, and generating course reports.

## What I worked on

- Created a `REGISTRAR_LOG` table and a sequence to keep track of registrar actions.
- Created functions to check grades, student names, available course seats, student averages, and enrollment eligibility.
- Created procedures to log actions, round scores, enroll students, record scores, and recalculate GPA.
- Added batch GPA recalculation for active students.
- Created a course report using cursors.
- Tested the module with different enrollment and score scenarios.

## Project files

The SQL scripts are organized by phase:

1. `01_setup_and_baseline.sql` – creates the log table and sequence, and runs the baseline queries.
2. `02_functions.sql` – creates and tests the helper functions.
3. `03_procedures.sql` – creates the main procedures.
4. `04_batch_and_reports.sql` – handles batch GPA updates and course reports.
5. `05_registration_day_test.sql` – runs the registration-day integration test.

## How to run

1. Open Oracle SQL Developer or another Oracle SQL environment.
2. Connect to the database that contains the assignment tables, including `STUDENTS`, `COURSES`, and `ENROLLMENTS`.
3. Run the SQL scripts in the order listed above.
4. Enable `DBMS_OUTPUT` before running the test scripts so you can see the procedure messages and reports.

The scripts use the existing assignment tables and data, so those need to be available before running the module.

## Testing

I tested successful and rejected enrollment requests, score validation and rounding, GPA recalculation, course reports, and the registrar log.

The registration-day test ends with a `ROLLBACK`, so the test changes are undone. The report records the expected final check of **75 enrollments** and **0 test log rows** after the rollback.

## Student

**Kenny Niyonshuti**  
Student ID: **29367**  
Course: **INSY 8311 – Database Development with PL/SQL**  
Institution: **Adventist University of Central Africa (AUCA)**
