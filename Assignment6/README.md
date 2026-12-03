# Assignment 5

**Name:** Atete Simbi Aliyah Samuella
**ID:** 29538

## Overview
The main purpose is to make sure that the business rules are enforced
even when someone changes the database using direct SQL instead of using
the registrar package.

## Requirements

you are  required to have  an Oracle Database environment.

## Installation

1. Create or connect to your Oracle database.
2. Create the required tables:
   - `STUDENTS`
   - `COURSES`
   - `ENROLLMENTS`
   - `EMPLOYEES`
   - `DEPARTMENTS`
3. Insert the required sample data.
4. Open the SQL/PL/SQL scripts in Oracle SQL Developer.
5. Enable `DBMS_OUTPUT` to view PL/SQL results.


phase 0 
on grade mismatch i have : 13 rows  
capacity check i have :only 2 rows 
on format checking i have :51 rowsss

#Question 1: Mutating-table error and the capacity trigger

I first tried to put the course-capacity check inside
`trg_enrollments_before_insert`, which is a row-level trigger. The
trigger queried the `ENROLLMENTS` table while Oracle was still inserting
a row into that same table.

When I tested it with an `INSERT ... SELECT` statement, Oracle raised a
mutating-table error, normally `ORA-04091`. This means that the trigger
tried to read a table that was currently being changed by the statement.
Oracle prevents this because the table may be in an incomplete state
while the statement is running.
I solved this by moving the capacity check to
`trg_enrollments_capacity`, an AFTER STATEMENT trigger. It runs after
the INSERT or status UPDATE statement has finished processing its rows.
At that point, the trigger can query `ENROLLMENTS` to count Active
enrollments without querying a mutating table.

The statement-level trigger therefore checks the final result of the
whole statement and raises the course-full error if any course exceeds
its capacity
 Question 2: What does it mean that ALTER TRIGGER is DDL?

`ALTER TRIGGER` is a DDL statement because it changes a database object.
Oracle implicitly commits pending changes when DDL runs. Therefore,
trigger management is kept in a separate file from the Go-Live test, so
the test's data changes can be rolled back safely.

#   Question 3: Which Assignment 5 checks are now redundant?

The checks inside `registrar_pkg` for R3, R4, and R11 overlap with the
database triggers:

-   **R3:** Checking that a student is Active before enrollment.
-   **R4:** Checking that a course has available capacity.
-   **R11:** Checking the minimum GPA requirement for the course.

These checks are redundant as the only way to enforce the rules because
the triggers now enforce them at database level, including when someone
uses direct SQL.

I would keep the checks in `registrar_pkg` as well. They provide early
validation and clearer feedback to application users. The triggers
remain the final protection at database level, so users cannot bypass
the rules by avoiding the package.

#  Final verification

After running the scripts, verify the following:

-   All project triggers are `ENABLED`.
-   The project packages and package bodies are `VALID`.
-   The three Phase 0 baseline queries have been run again.
-   The Go-Live test has been rolled back.
-   The expected original data is restored: 75 enrollments, 50 students,
    and course 115 capacity of 35.
-   The audit table has no rows after rollback, if it was empty before
    the Go-Live test.

# Execution order

Run the project scripts in this order:

1.  `01_setup_and_baseline.sql`
2.  Trigger support package script.
3.  Phase 2 validation trigger script.
4.  Phase 3 audit and business-rule trigger script.
5.  `05_report_pkg_audit.sql`
6.  `06_go_live_test.sql`
7.  `07_trigger_management.sql`

Run the Go-Live test before trigger management. Do not put
`ALTER TRIGGER` statements inside the Go-Live transaction because DDL
causes implicit commits.