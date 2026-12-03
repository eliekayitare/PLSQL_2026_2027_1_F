Assignment 6: PL/SQL Triggers

Name: ISARO Kelly
Student ID: 20251SEN153

What this assignment is about

I used triggers, packages and cursors to protect the data in a student registration database. The triggers check the data, record changes to enrollments, and block actions that break the rules.

Files

My work is in separate SQL files. I started with 01_setup_and_baseline.sql, which creates the audit table and sequence and checks the data before any triggers exist. Next, 02_trg_support_pkg.sql holds the error codes, one error procedure and maintenance mode. The validation triggers are in 03_validation_triggers.sql, and the audit, cascade, capacity and maintenance triggers are in 04_audit_cascade_triggers.sql.

The reports for tuition, transcripts, courses and auditing are in 05_report_pkg_audit.sql. I test the rules with 06_go_live_test.sql, which rolls everything back at the end. 07_trigger_management.sql lists, disables and enables triggers and repeats the first checks. Finally, q1_mutating_experiment.sql shows the mutating table error.

My approach:

 I checked the data. I looked for wrong grades, courses over capacity and badly formatted names or emails. I found 9 grade mismatches and no rows for the other two checks.

Where did I put the things that many triggers share In one package, trg_support_pkg. It keeps the error codes and messages in one place. I tested it before using it.

 I used row-level triggers when I needed the old and new values of a row, such as for the audit. I used statement-level triggers when I needed to check the whole table, such as for course capacity.

How did I build the reports? I used cursor FOR loops, explicit cursors and a cursor with a parameter.

How did I test without keeping the changes? I ended the Go-Live test with ROLLBACK, so the data went back to how it was.

The mutating table experiment

It shows what happens when a row-level trigger reads the same table that is being changed.


I ran q1_mutating_experiment.sql. It creates a row-level trigger called trg_exp_capacity_row, which counts the Active enrollments in ENROLLMENTS. Then I ran one INSERT ... SELECT that tries to add two rows at once, for students 1010 and 1020 in course 115.

What I got?

ORA-04091 mutating table error

ORA-04091: table SYSTEM.ENROLLMENTS is mutating, trigger/function may not see it
What does the error mean?

"Mutating" means the table is in the middle of being changed. A row-level trigger runs once for each row, while the statement is still working. If the trigger counted the table at that moment, it could see a half-finished result. Oracle does not allow this, so it stops the statement with an error and no rows are added.

Why does a statement-level trigger fix it?

A statement-level trigger runs once for the whole statement, not once for each row. My trigger trg_enrollments_capacity runs after the statement has added or updated all the rows. The table is no longer changing, so the trigger can safely count the Active enrollments. If a course has too many students, the trigger raises an error and Oracle undoes the whole statement. Test G10 showed this: the insert into a full course was undone.

Test results

In the run shown in my PDF, most Go-Live checks passed, but two failed:

G6 (GPA too low for a 500-level course): no error was raised. The test used course 110, and the audit report shows that this insert went into CS404, which is not a 500-level course.
G17 (audit row count): it counted 2 inserts instead of 1. The extra row came from the G6 insert that should have been blocked.

Challenges I faced
Mutating table error: a row-level trigger could not check course capacity, so I used a statement-level trigger.
Test data did not match: student 1001 does not exist in my data. In the G4 test I used the first student in the table instead. The transcript for 1001 printed "Unknown student".
Failed tests: G6 and G17 failed in my run, as explained above.
Unknown names in the audit report: some enrollments show "Unknown student".

Lessons I learned
A row-level trigger should not query the table it is defined on.
Statement-level triggers are good for rules that depend on many rows.
One support package makes error messages consistent and easier to change.
Test data must be checked before testing. A wrong ID can make a test fail or prove nothing.
Testing with more than one row matters, because some errors do not show with a single row.
ROLLBACK lets me test safely without changing the real data.