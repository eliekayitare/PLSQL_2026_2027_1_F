# NAMES: SEZERANO PACIFIC
# ID: 29732
# PL/SQL ASSIGNMENT6

# 1. Project overview

This project uses Oracle PL/SQL packages and database triggers to
protect student registration data. It validates student information,
controls enrollment rules, checks course capacity, calculates grades,
records changes in an audit table, and produces reports.

The main purpose is to make sure that the business rules are enforced
even when someone changes the database using direct SQL instead of using
the registrar package.

# 2. Project files and phases

  -----------------------------------------------------------------------
  File                                Purpose
  ----------------------------------- -----------------------------------
  `01_setup_and_baseline.sql`         Creates the `ENROLLMENT_AUDIT`
                                      table and its sequence, then runs
                                      the three baseline queries.

  `01_trg_support_pkg.sql`            Defines standard error codes and
                                      maintenance-mode methods in
                                      `trg_support_pkg`.

  Phase 2 trigger script              Validates student details,
                                      enrollment eligibility, scores,
                                      grades, and course
                                      deletion/capacity changes.

  Phase 3 trigger script              Audits enrollment changes, drops a
                                      student's active enrollments when
                                      their status changes, checks course
                                      capacity, and blocks enrollment
                                      changes during maintenance mode.

  `05_report_pkg_audit.sql`           Extends `report_pkg` with the
                                      `audit_report` procedure.

  `06_go_live_test.sql`               Tests the business rules using
                                      direct SQL and rolls back the test
                                      data.

  `07_trigger_management.sql`         Allows the DBA to inspect, disable,
                                      test, and re-enable triggers and
                                      verify database objects.
  -----------------------------------------------------------------------

# 3. Phase 0: Audit table and baseline queries

# 3.1 Audit table

The `ENROLLMENT_AUDIT` table stores a history of changes made to
enrollments. It records the enrollment, student, course, action (`I`,
`U`, or `D`), old and new status, score and grade, the database user,
and the time of the change.

The sequence `ENROLLMENT_AUDIT_SEQ` generates audit IDs.

# 3.2 Baseline query results

The three baseline queries check the data before the triggers are used.

  ------------------------------------------------------------------------
  Baseline query        What it checks             Number of rows returned
  --------------------- --------------------- ----------------------------
  Query 1               Enrollments where the    **\[Enter your actual row
                        stored grade does not                    count\]**
                        match the grade       
                        calculated from the   
                        score.                

  Query 2               Courses whose number     **\[Enter your actual row
                        of Active enrollments                    count\]**
                        is greater than their 
                        capacity.             

  Query 3               Students whose first     **\[Enter your actual row
                        name, last name, or                      count\]**
                        email is not in the   
                        required format.      
  ------------------------------------------------------------------------

**Important:** Enter the actual row counts shown by Oracle SQL Developer
when you ran each query in Phase 0. The SQL file contains the queries
but does not contain their result counts, so these values must come from
your execution.

# 3.3 README Question 1: Mutating-table error and the capacity trigger

I first tried to put the course-capacity check inside
`trg_enrollments_before_insert`, which is a row-level trigger. The
trigger queried the `ENROLLMENTS` table while Oracle was still inserting
a row into that same table.

When I tested it with an `INSERT ... SELECT` statement, Oracle raised a
mutating-table error, normally `ORA-04091`. This means that the trigger
tried to read a table that was currently being changed by the statement.
Oracle prevents this because the table may be in an incomplete state
while the statement is running.

**Screenshot of the error:**\
\[Insert your screenshot of the ORA-04091 error here.\]

I solved this by moving the capacity check to
`trg_enrollments_capacity`, an AFTER STATEMENT trigger. It runs after
the INSERT or status UPDATE statement has finished processing its rows.
At that point, the trigger can query `ENROLLMENTS` to count Active
enrollments without querying a mutating table.

The statement-level trigger therefore checks the final result of the
whole statement and raises the course-full error if any course exceeds
its capacity.

# 4. Phase 1: Trigger support package

The `trg_support_pkg` package provides shared application error
constants and methods.

It defines errors from `-20101` to `-20109`, a `raise_error` procedure,
and methods to switch maintenance mode ON or OFF and check its status.
The triggers use this package to return consistent errors.

# 5. Phase 2: Row-level validation triggers

The Phase 2 triggers validate individual rows:

-   `trg_students_validate` formats student names and email addresses,
    sets the default status, and validates student information.
-   `trg_enrollments_before_insert` supplies default enrollment date and
    status, checks that the student is Active, and checks the GPA
    requirement for 500-level CS courses.
-   `trg_enrollments_score` validates scores, rounds scores to the
    nearest 0.5, calculates the grade, and prevents independent grade
    changes.
-   `trg_courses_protect` prevents deleting a course that has
    enrollments and prevents reducing capacity below the number of
    Active enrollments.

# 6. Phase 3: Audit, capacity, cascade, and maintenance triggers

-   `trg_enrollments_audit` records INSERT, UPDATE, and DELETE
    operations in `ENROLLMENT_AUDIT`.
-   `trg_students_status_cascade` changes a student's Active enrollments
    to Dropped when the student changes from Active to a non-Active
    status.
-   `trg_enrollments_capacity` checks course capacity after an INSERT or
    status UPDATE statement.
-   `trg_enrollments_maintenance` blocks enrollment INSERT, UPDATE, and
    DELETE statements while maintenance mode is ON.

# 7. Phase 4: Audit report

The `report_pkg.audit_report` procedure displays enrollment audit
history from the requested timestamp. It uses an explicit outer cursor
to find enrollments with audit records and a parameterized inner cursor
to display their changes in chronological order.

It prints the student name, course code, action, old and new score, old
and new grade, database user, and change time. It also reports the total
number of inserts, updates, and deletes.

# 8. Phase 5: Go-Live test and trigger management

# 8.1 File 6 --- `06_go_live_test.sql`

**Purpose:** To test whether the database triggers enforce the business
rules using direct SQL statements. It tests valid and invalid
operations, checks the audit records, calls the audit report, and rolls
back the test changes to restore the original data.

The tests are labelled G1 to G18. Tests that expect an application error
compare `SQLCODE` with the corresponding `trg_support_pkg` error
constant.

# 8.2 File 7 --- `07_trigger_management.sql`

**Purpose:** To help the database administrator inspect and manage
triggers. It lists triggers, disables the audit trigger for a test,
checks that no audit record is written by that test, rolls back the test
update, enables the trigger again, verifies object status, and runs the
three baseline queries.

# 8.3 README Question 2: What does it mean that ALTER TRIGGER is DDL?

`ALTER TRIGGER` is a DDL statement because it changes a database object.
Oracle implicitly commits pending changes when DDL runs. Therefore,
trigger management is kept in a separate file from the Go-Live test, so
the test's data changes can be rolled back safely.

# 8.4 README Question 3: Which Assignment 5 checks are now redundant?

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

# 9. Final verification

After running the scripts, verify the following:

-   All project triggers are `ENABLED`.
-   The project packages and package bodies are `VALID`.
-   The three Phase 0 baseline queries have been run again.
-   The Go-Live test has been rolled back.
-   The expected original data is restored: 75 enrollments, 50 students,
    and course 115 capacity of 35.
-   The audit table has no rows after rollback, if it was empty before
    the Go-Live test.

# 10. Execution order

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
