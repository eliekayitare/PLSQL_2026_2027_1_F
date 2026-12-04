Assignment 6: PL/SQL Triggers

Name: Ingabire Alicia  
ID:20251SEN126

 What this assignment covers

This assignment focuses on using PL/SQL triggers, packages and cursors to enforce rules and maintain data integrity in a student registration database. I implemented triggers to validate records, monitor changes to enrollments and prevent database operations that do not follow the defined business rules.

 Files

I divided the project into several SQL scripts to make the implementation easier to organize and understand.

- 01_setup_and_baseline.sql – Creates the audit table and sequence and performs initial checks on the database before triggers are introduced.
- 02_trg_support_pkg.sql – Defines the common error codes, error-handling procedure and maintenance mode.
- 03_validation_triggers.sql – Contains the triggers responsible for checking and validating data.
- 04_audit_cascade_triggers.sql – Implements auditing, cascading operations, course capacity checks and maintenance-related triggers.
- 05_report_pkg_audit.sql – Contains the reporting functionality for tuition, transcripts, courses and audit information.
- 06_go_live_test.sql – Runs tests to confirm that the database rules and triggers work as expected.
- 07_trigger_management.sql – Provides commands for viewing, disabling and enabling triggers, as well as repeating the initial checks.
- q1_mutating_experiment.sql – Demonstrates the Oracle mutating table error.

 My approach

Before implementing the triggers, I examined the existing database records to identify possible data-quality problems.

I checked for grade inconsistencies, courses that had exceeded their maximum capacity and incorrectly formatted names or email addresses. The checks identified 9 grade mismatches, while the other two checks did not return any records.

 How did I manage shared trigger functionality?

Instead of repeating common error-handling code in different triggers, I created a package called trg_support_pkg.

This package stores the shared error codes and messages, provides an error procedure and manages maintenance mode. Having these functions in one place makes the triggers easier to maintain and keeps the error messages consistent.

I tested the package independently before connecting it to the triggers.

 How did I choose between row-level and statement-level triggers?

I selected the trigger type according to the operation that needed to be performed.

Row-level triggers were useful when I needed to access individual records and compare their old and new values. I mainly used them for recording changes in the audit table.

Statement-level triggers were more suitable for operations that required checking multiple records together, particularly when enforcing course capacity rules.

 How did I implement the reports?

I used PL/SQL cursors to retrieve and process information for the different reports.

The implementation includes cursor FOR loops, explicit cursors and parameterized cursors. These techniques helped me retrieve the required records and display information about tuition, transcripts, courses and auditing.

How did I prevent test changes from being saved?

I included a ROLLBACK statement at the end of 06_go_live_test.sql.

This allowed me to execute the tests and observe how the triggers responded without permanently keeping the changes made during testing.

The mutating table experiment

This experiment was created to demonstrate why a row-level trigger should not query the same table that is currently undergoing a modification.

I executed q1_mutating_experiment.sql, which creates a row-level trigger named trg_exp_capacity_row.

The trigger attempts to count the active enrollments in the ENROLLMENTS table. After creating it, I executed an INSERT ... SELECT statement that attempted to add two enrollment records for students 1010 and 1020 in course 115.

What happened?

Oracle returned the following error:

ORA-04091: table SYSTEM.ENROLLMENTS is mutating, trigger/function may not see it

Explanation of the error

A mutating table is a table that is currently being changed by an SQL operation.

In this case, the row-level trigger executes separately for each inserted record. While the insert statement is still processing, the trigger attempts to read the ENROLLMENTS table to calculate the number of active students.

Oracle prevents this because the table is still undergoing changes, and the trigger could otherwise read an incomplete or inconsistent result.

Consequently, Oracle raises the mutating table error and prevents the operation from completing.

 How does a statement-level trigger solve the problem?

A statement-level trigger executes once after the entire SQL statement has finished rather than executing separately for every affected row.

I used the statement-level trigger trg_enrollments_capacity to perform the course capacity validation after the insert or update operation.

Because the statement has completed, the trigger can safely check the active enrollment count.

If the number of active enrollments exceeds the permitted course capacity, the trigger raises an error and the entire SQL statement is rolled back.

This was demonstrated in test G10, where an attempt to insert records into a full course was rejected successfully.

 Test results

The Go-Live testing showed that most of the implemented database rules worked as expected. However, two tests produced results that were different from what I expected.

G6 – GPA requirement for a 500-level course

This test was designed to verify that students with a GPA below the required level could not register for a 500-level course.

However, the expected error was not raised. After checking the audit report, I discovered that the test used course 110, which was identified as CS404 rather than a 500-level course.

Therefore, the test did not properly test the intended GPA restriction.

G17 – Audit row count

This test was expected to record one insert in the audit table, but the result showed two inserts.

The additional audit record was generated by the G6 operation, which had been allowed to proceed instead of being rejected.

This explains why the audit count was higher than expected.

 Challenges I faced

- Mutating table error: I initially used a row-level trigger to check the total number of active enrollments. Oracle raised ORA-04091 because the trigger attempted to query the table being modified. I addressed this by using a statement-level trigger for the capacity validation.
- Incorrect test records: Student 1001 was not available in the existing database. For the G4 test, I selected the first available student instead. Consequently, the transcript report for student 1001 displayed "Unknown student."
- Unsuccessful test cases: G6 and G17 did not produce the expected outcomes. The G6 test used a course that was not at the required level, and the additional insert affected the audit count in G17.

Lessons I learned

- Row-level triggers should not query the same table that is currently being modified because this can result in a mutating table error.
- Statement-level triggers are useful for enforcing rules that depend on the overall condition of a table.
- Organizing common error-handling functions in a package improves code consistency and simplifies maintenance.
- It is important to verify test data before executing database tests to avoid misleading results.
- Testing operations that affect multiple records helps identify problems that may not appear when only one record is involved.
- The ROLLBACK command is useful for testing because it allows database operations to be examined without permanently saving the changes.