# INSY 8311 – Database Development with PL/SQL

# Assignment 6: Guarding the Registrar Data – Triggers

## Student Information

- **Student Name: Icyiza Uwase Jessica
- **Student ID: 29759
- **Course: INSY 8311 – Database Development with PL/SQL
- **University: Adventist University of Central Africa (AUCA)
- **Database:Oracle Database XE
- **Schema/User:** LECTURER

---

# 1. Introduction

This assignment focuses on implementing database triggers to strengthen the Registrar Module developed in Assignments 4 and 5. 
The main objective is to ensure that important business rules are automatically enforced whenever data is inserted, updated or
 deleted, even when users interact directly with database tables instead of using the procedures and functions in the Registrar Module.
The project introduces BEFORE and AFTER triggers, row-level and statement-level triggers, auditing, cascading updates, exception handling
 and trigger management. It also reuses the existing `reg_util_pkg` and `report_pkg` packages and introduces a new package called `trg_support_pkg`.

# 2. Project Objectives

The main objectives of this assignment were to:

- Enforce data validation rules directly at the database level.
- Maintain consistency in student and enrollment records.
- Prevent enrollment of inactive students and students who do not meet course requirements.
- Prevent courses from exceeding their enrollment capacity.
- Automatically calculate scores and corresponding letter grades.
- Record enrollment changes using an audit table.
- Implement maintenance mode to restrict enrollment modifications.
- Generate an audit report showing changes made to enrollment records.
- Verify that all triggers work correctly through direct SQL statements.

# 3. Project Structure

The Assignment6 folder contains the following SQL scripts:


Assignment6

 01_setup_and_baseline.sql
 02_trg_support_pkg.sql
 03_validation_triggers.sql
 04_audit_cascade_triggers.sql
 05_report_pkg_audit.sql
 06_go_live_test.sql
 07_trigger_management.sql
 README.md
 29759_jessica_icyiza_Assignment6.pdf


# 4. Implementation Phases

## Phase 0: Setup and SQL Baseline

Objective: Create the enrollment audit table and establish the initial state of the database before implementing triggers.

### Implementation

The `ENROLLMENT_AUDIT` table was created to store information about changes made to enrollment records. It records the enrollment ID,
 student ID, course ID, action performed, old and new values, database user and timestamp.

A sequence named `ENROLLMENT_AUDIT_SEQ` was also created to generate unique audit IDs.

Three baseline SQL queries were executed:

1. Grade mismatches: Identified enrollment records whose stored letter grades did not correspond to their scores.
2. Course capacity: Identified courses with more active enrollments than their maximum capacity.
3. Student formatting: Identified student records with incorrectly formatted names or email addresses.


## Phase 1: trg_support_pkg – Error Codes and Maintenance Mode

Objective: Develop a shared package for handling trigger errors and controlling maintenance mode.

### Implementation

The package `trg_support_pkg` was created with error-code constants corresponding to the validation rules R1–R11.

The package contains:

- Error-code constants for validation failures.
- `raise_error`, which generates standardized application error messages.
- `set_maintenance_mode`, which switches maintenance mode on or off.
- `is_maintenance_mode`, which checks the current maintenance mode.

A private package variable was used to maintain the maintenance-mode state, initialized to FALSE.

### Testing and Results

[Describe how you tested two different error codes, checked SQLCODE and SQLERRM, and verified the existing reg_util_pkg functions.]

## Phase 2: Row-Level Validation Triggers (BEFORE)

Objective: Implement BEFORE row-level triggers to validate and standardize data before changes are stored.

### Triggers Implemented

- trg_students_validate 
- trg_enrollments_before_insert
- trg_enrollments_score
- trg_courses_protect


### Implementation

1. trg_students_validate
This trigger validates student information. It trims unnecessary spaces, formats names using INITCAP, converts 
email addresses to lowercase, assigns the default status when none is supplied, and rejects invalid email addresses or statuses.

2. trg_enrollments_before_insert
This trigger supplies the default enrollment date and status. It also checks whether the student is active and whether
 the student meets the GPA requirement for 500-level courses.

3. trg_enrollments_score
This trigger validates scores, ensures that they are within the permitted range, rounds them to the nearest 0.5, and 
automatically derives the correct letter grade. It also prevents users from changing a grade independently of its score.

4. trg_courses_protect
This trigger protects course records by preventing the deletion of courses that have enrollments and preventing course 
capacity from being reduced below the number of active enrollments.

### Testing and Results

During Phase 2, I tested the triggers responsible for auditing enrollment changes, cascading updates, course capacity enforcement,
and maintenance mode. I expected INSERT, UPDATE, and DELETE operations to be recorded in the audit table, suspended students' active
enrollments to be automatically dropped, and attempts to exceed course capacity or perform restricted operations during maintenance 
mode to be rejected. The actual results matched these expectations. I encountered some SQL and PL/SQL errors during implementation, 
but I investigated and corrected them before rerunning the tests. All final tests produced the expected results successfully.

## Phase 3: Audit, Cascade and Statement-Level Triggers

Objective: Implement triggers that record enrollment changes, automatically update related records and enforce rules 
requiring statement-level validation.

### Triggers Implemented

- trg_enrollments_audit
- trg_students_status_cascade
- trg_enrollments_capacity
- trg_enrollments_maintenance

### Implementation
1. trg_enrollments_audit
This AFTER row-level trigger records every INSERT, UPDATE, and DELETE operation performed on the ENROLLMENTS table. It stores 
the action performed, old and new values, the database user, and the date and time of the change.

2. trg_students_status_cascade
This AFTER row-level trigger responds when a student's status changes from Active to another status. It automatically changes
 the student's active enrollments to Dropped and displays the number of affected records.

3. trg_enrollments_capacity
This AFTER statement-level trigger checks the number of active enrollments after an INSERT or relevant UPDATE statement. It 
prevents a course from exceeding its maximum capacity.

4. trg_enrollments_maintenance
This BEFORE statement-level trigger checks whether maintenance mode is enabled. If it is enabled, INSERT, UPDATE, and DELETE 
operations on ENROLLMENTS are rejected



### Testing and Results

I successfully tested auditing, cascading updates, course capacity, and maintenance mode. The tests confirmed that changes were
 properly recorded, suspended students' enrollments were automatically dropped, course capacity limits were enforced, and 
mode blocked restricted operations until disabled.

### README Question 1: Why does the capacity check belong in a statement-level trigger?

### Question 1: Why does the capacity check belong in a statement-level trigger?

Initially, checking course capacity inside the row-level trigger `trg_enrollments_before_insert` may
seem appropriate. However, when an `INSERT ... SELECT` statement inserts multiple enrollment records,the trigger fires 
for each row while the ENROLLMENTS table is still being modified. Querying the same table from a row-level trigger causes
the mutating-table error (ORA-04091).A statement-level trigger solves this problem because it executes after the entire 
INSERT or UPDATE statement has finished. At this point, the ENROLLMENTS table is no longer mutating, allowing the trigger
to count active enrollments for each course and compare them with `max_students`. If a course exceeds its capacity, the trigger raises
the appropriate application error and the entire statement is undone.

Therefore, a statement-level trigger is more suitable because it checks the final state of the table after all affected rows have been processed.

## Phase 4: Audit Report

Objective: Extend the existing `report_pkg` package with a procedure that displays the history of enrollment changes.

### Implementation

A new public procedure named `audit_report` was added to the existing `report_pkg` package.

The procedure uses:

- An explicit outer cursor to retrieve distinct enrollments with audit records.
- A parameterized inner cursor to retrieve audit records for each enrollment.
- A cursor FOR loop to process individual audit records.
- CASE statements to count INSERT, UPDATE and DELETE operations.
- DBMS_OUTPUT.PUT_LINE to display the audit report.

The report displays enrollment details, student names, course codes, old and new scores, old and 
new grades, the user responsible for the change and the time of the operation.

### Testing and Results

I successfully compiled the report_pkg package and executed the report_pkg.audit_report procedure using DBMS_OUTPUT.
 I verified that the report correctly displayed the enrollment audit records, including the actions performed (INSERT, UPDATE, and DELETE), 
old and new values, usernames, and timestamps. I also checked the action totals to confirm that the number of recorded operations for each 
action was calculated and displayed correctly.
 
## Phase 5: Go-Live Testing and Trigger Management

Objective: Verify that all database rules are enforced through direct SQL statements without using the registrar_pkg procedures.

### Go-Live Testing

The Go-Live test script contains 18 tests, G1–G18.

These tests cover:

- Grade correction.
- Student data formatting.
- Invalid student email and status rejection.
- Default enrollment date and status.
- GPA restrictions.
- Automatic enrollment dropping.
- Inactive student enrollment rejection.
- Course capacity validation.
- Score rounding and grade calculation.
- Invalid score and independent grade-change rejection.
- Course deletion protection.
- Maintenance mode.
- Audit record verification.
- Transaction rollback verification.

### Testing Results

The Phase 5 go-live tests were completed successfully. I verified that the enrollment rules (R3, R4 and R11) were correctly enforced,
including student status, course capacity, and GPA requirements. I also tested the behaviour of the procedures and triggers to confirm
that invalid enrollment attempts were rejected with the appropriate error messages. Some errors encountered during testing were investigated
and corrected by adjusting the queries and implementation.The final actual results matched the expected results, and the tests confirmed that
the system was functioning correctly.

### Trigger Management

The trigger management script was used to:

- List triggers using USER_TRIGGERS.
- Disable the enrollment audit trigger temporarily.
- Verify that no audit record was generated while the trigger was disabled.
- Roll back the test transaction.
- Re-enable the audit trigger.
- Verify that all triggers and the required package were VALID and ENABLED.
- Execute the three baseline queries again.

### README Question 2: What happens when ALTER TRIGGER is executed?

### Question 2: What happens when ALTER TRIGGER is executed?

ALTER TRIGGER` is a Data Definition Language (DDL) statement because it changes the definition or operational state of a database object.
In Oracle, executing a DDL statement causes an implicit COMMIT before and after the statement. This means that any uncommitted changes in 
the current transaction are committed before the trigger is altered and cannot be undone using a subsequent ROLLBACK.For this reason, trigger
 management operations, such as disabling and enabling triggers, are kept separate from the Go-Live test script. The Go-Live tests must run 
within one transaction so that all test changes can be rolled back, restoring the database to its original state. Keeping DDL operations 
outside this transaction prevents accidental commits and ensures that the rollback verification remains reliable.

### README Question 3: Which checks in registrar_pkg have become redundant?

Although keeping these checks means some database lookups are repeated, it provides better user feedback and allows the
procedure to handle errors before reaching the triggers. More importantly, the triggers provide an additional layer of 
protection if enrollment is performed through another method. If a trigger is disabled, the checks in registrar_pkg still help enforce the rules.
Therefore, I would retain the checks to improve reliability and maintain data integrity, despite the small performance cost of duplication.

# 5. Important Design Decisions

>Triggers: I used row-level triggers when individual enrollment records needed to be checked or audited, 
and statement-level triggers for operations that required action once per SQL statement.

>Package reuse: I reused existing packages and procedures instead of repeating code, making the implementation 
more organized and reducing unnecessary duplication.

>Error handling: I used centralized error handling with clear error codes and messages to ensure that invalid operations
 were rejected appropriately.

>Audit logging: I implemented audit logging to keep track of enrollment changes, including the actions performed, old and 
new values, users, and timestamps.

>Maintenance mode: I introduced maintenance mode to temporarily restrict certain operations and prevent unwanted changes 
while the system was under maintenance.

>Transaction management: I considered transaction control to ensure that database changes remained consistent and that
 failed operations did not leave incomplete updates.

# 6. Challenges Encountered and Solutions

. Long and complex queries: Some queries were difficult to understand, so I broke them into smaller sections and practised until I understood them.
. Understanding triggers: Writing long triggers with multiple conditions was challenging, but studying their structure helped me understand how they work.
. Audit procedures and cursors: Nested and parameterized cursors were difficult to follow, so I practised retrieving and displaying records step by step.
. Debugging errors: I encountered SQL and PL/SQL errors, which I resolved by reviewing error messages, correcting my code, and retesting.
. Connecting different components: Understanding how triggers, packages, procedures, and audit tables work together was challenging, but 
implementing and testing them separately helped me.

# 7. Lessons Learned

Through this assignment, I gained practical experience in:

- Creating and managing BEFORE and AFTER triggers.
- Understanding the difference between row-level and statement-level triggers.
- Using :NEW and :OLD to access record values.
- Applying INSERTING, UPDATING and DELETING predicates.
- Implementing centralized error handling using packages.
- Understanding and avoiding the mutating-table problem.
- Creating audit trails to track database changes.
- Implementing cascading updates.
- Using explicit and parameterized cursors.
- Understanding transaction management and trigger dependencies.
- Testing database rules through direct SQL statements.

# 8. Conclusion

This assignment provided practical experience in strengthening database integrity through PL/SQL triggers. By implementing validation, auditing, cascading updates, capacity checks and maintenance mode, the Registrar Module was extended to enforce important business rules directly within the database.
The project also improved my understanding of how packages, procedures, functions, cursors and triggers work together to maintain data consistency and reliability.

Final verification:all the queries were tested successfully and those that had errors were debbuged successfully