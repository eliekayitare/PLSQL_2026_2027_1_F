
## Registrar Module 2.0 - Assignment 5: packages

Names: Umulisa Rugira Cynthia | id: 29581
database development with pl/sql

## how to run
Run them in this order:

   - `01_setup_and_baseline.sql`
   - `02_trg_support_pkg.sql`
   - `03_validation_triggers.sql`
   - `04_audit_cascade_triggers.sql`
   - `05_report_pkg_audit.sql`
   - `06_go_live_test.sql`
   - `07_trigger_management.sql`

## How triggers work together

| Trigger                       | Table   and Timing / level   | Rules       |
| ----------------------------- | ----------- | ---------------- | ----------- |
| trg_students_validate         | students    = before row       | R1          |
| trg_enrollments_before_insert | enrollments = before row       | R2, R3, R11 |
| trg_enrollments_score         | enrollments = before row       | R5, R6      |
| trg_courses_protect           | courses     = before row       | R9          |
| trg_enrollments_audit         | enrollments = after row        | R7          |
| trg_students_status_cascade   | students    = after row (when) | R8          |
| trg_enrollments_capacity      | enrollments = after statement  | R4          |
| trg_enrollments_maintenance   | enrollments = before statement | R10         |

## Question 1 - Phase 3

A row-level trigger runs for each individual row while the table is still being changed. If it tries to check the same ENROLLMENTS table, Oracle may produce a mutating-table error.

A statement-level trigger runs after the entire SQL statement finishes. Therefore, it can safely check the total number of active enrollments in each course.

## Question 2 - Phase 5

ALTER TRIGGER is a DDL (Data Definition Language) statement.

DDL statements automatically commit pending transactions in Oracle.

This means that if I have made changes that I have not committed, executing ALTER TRIGGER can commit those changes automatically.

That is why trigger management is kept separate from the Go-Live testing script. The Go-Live tests need to use ROLLBACK to restore the original database without accidentally committing test changes.

## Question 3 - Phase 5

The checks for the following rules have become redundant:
- R3: Checking whether a student is Active before enrollment.
- R4: Checking whether a course has available capacity.
- R11: Checking whether a student's GPA is at least 3.0 for a 500-level course.
These rules are now enforced automatically by database triggers.

Design Decisions
1. Trigger Timing: Used BEFORE triggers for validation and AFTER triggers for auditing and cascading updates.
Used in: trg_students_validate, trg_enrollments_audit.

2. Trigger Level: Used row-level triggers for individual records and statement-level triggers for checking multiple records.
Used in: trg_enrollments_score, trg_enrollments_capacity.

3. Error Handling: Used trg_support_pkg.raise_error to provide consistent error messages when a rule is violated.
Used in: All validation triggers.

4. Grade Calculation: Reused reg_util_pkg functions to round scores and calculate letter grades instead of repeating code.
Used in: trg_enrollments_score.

5. Audit Logging: Recorded INSERT, UPDATE and DELETE operations to keep track of enrollment changes.
Used in: trg_enrollments_audit.

6. Course Capacity: Checked active enrollments after each statement to prevent courses from exceeding their capacity.
Used in: trg_enrollments_capacity.

7. Maintenance Mode: Blocked enrollment changes whenever maintenance mode was enabled.
Used in: trg_enrollments_maintenance.

8. Code Reusability: Used shared packages and constants instead of hardcoding values, making the code easier to maintain.
Used in: trg_support_pkg, reg_constants_pkg and reg_util_pkg.

## Lesson learned
1. I learned to validate data before it is inserted or updated.

2. I learned how to use different triggers, such as BEFORE, AFTER, row-level and statement-level triggers.

3. I learned how to maintain data accuracy by automatically calculating grades and checking course capacity.

4. I learned the importance of audit trails in tracking who changed data and when.

## Challenges Faced
Learning how triggers execute automatically when data changes.

2. Data validation: Ensuring student information is correct, for example, rejecting invalid email addresses.

3. Course capacity: Preventing enrollment when a course is already full.

4. Grade calculation: Automatically calculating letter grades from students' scores.

5. Audit records: Recording changes to enrollment data, including old and new values.