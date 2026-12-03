# Assignment 6 - Guarding the Registrar Data (Triggers)
Student: Mugisha Uwase Talia | ID: 29211
Course: INSY 8311 - Database Development with PL/SQL

## 1. How the project is organised
Run the scripts in order on the lecturer schema (XEPDB1), with SET SERVEROUTPUT ON, using F5.

Script                         Phase                Content 

 01_setup_and_baseline.sql      0                  ENROLLMENT_AUDIT, ENROLLMENT_AUDIT_SEQ, three baseline queries 
 02_trg_support_pkg.sql         1                  trg_support_pkg: error codes, raise_error, maintenance mode 
 03_validation_triggers.sql     2                  four BEFORE row triggers 
 04_audit_cascade_triggers.sql  3                audit, cascade, capacity and maintenance triggers, and the mutating-table experiment 
 05_report_pkg_audit.sql        4                report_pkg with the new audit_report 
 06_go_live_test.sql            5                Go-Live test G1 to G18, ends with ROLLBACK 
 07_trigger_management.sql      5                trigger management for the administrator 

The Assignment 5 packages (reg_constants_pkg, reg_util_pkg, report_pkg) must be VALID first.

## 2. How the triggers work together
 Trigger                             Table                     Timing / level              Rules 

 trg_students_validate              STUDENTS                     BEFORE row                  R1 
 trg_enrollments_before_insert     ENROLLMENTS                   BEFORE row             R2, R3, R11 
 trg_enrollments_score             ENROLLMENTS                   BEFORE row               R5, R6 
 trg_courses_protect               COURSES                       BEFORE row                R9 
 trg_enrollments_audit             ENROLLMENTS                   AFTER row                 R7 
 trg_students_status_cascade       STUDENTS                    AFTER row, with WHEN        R8 
 trg_enrollments_capacity          ENROLLMENTS                 AFTER statement             R4 
 trg_enrollments_maintenance       ENROLLMENTS                 BEFORE statement            R10 

The cascade trigger updates ENROLLMENTS, so the ENROLLMENTS triggers run again for those updates (audit, maintenance and capacity). All errors go through trg_support_pkg.raise_error, so they all have the same format.

**Order in which the triggers fire for an INSERT on ENROLLMENTS:**
1. BEFORE statement: trg_enrollments_maintenance (R10).
2. BEFORE row: trg_enrollments_before_insert (R2, R3, R11), then trg_enrollments_score (R5, R6).
   The second one uses FOLLOWS, so this order is certain.
3. The row is saved, and the primary key and foreign keys are checked.
4. AFTER row: trg_enrollments_audit (R7).
5. AFTER statement: trg_enrollments_capacity (R4).

## 3. Design decisions
- Error messages and the maintenance flag are kept in trg_support_pkg, so the triggers stay short and do not contain error numbers. The flag is a private package variable and can only be changed through set_maintenance_mode.
- Rules that need to check other rows in the same table (R4) are handled by a statement-level trigger. Rules that check only one row are handled by row-level triggers.
- Triggers reuse reg_util_pkg.letter_grade and reg_util_pkg.round_score and the constants in reg_constants_pkg.
  Two text values remain because they cannot be taken from a constant: 'Active' in the WHEN clause (plain SQL cannot use package constants) and 'Dropped' (there is no constant for it).
- In trg_enrollments_before_insert I use MAX() to read the student and course information. MAX() returns one row even when there is no matching record. Unknown IDs are rejected by the foreign keys, as the task requires, so I do not repeat that check.
- ENROLLMENT_AUDIT is created using CREATE TABLE AS SELECT, so its columns have the same data types as ENROLLMENTS.
- No trigger or procedure uses COMMIT or ROLLBACK. The Go-Live test decides what to do using its final ROLLBACK.
- audit_report adds the status change to a line only when the status has changed (for the cascade).

## 4. Baseline results (Phase 0)
- Grade mismatches: <<number>> rows. Capacity check: <<number>> rows (an empty result means no course is over capacity).
  Formatting check: <<number>> rows.
- After the Go-Live test and trigger management, the same queries returned: <<numbers>>.

## 5. README questions

**Question 1 (Phase 3): the capacity check inside trg_enrollments_before_insert.**
When I put the check in a row-level trigger and tested it with INSERT ... SELECT, I got the error
<<paste the exact error from your screenshot, expected ORA-04091: table ... ENROLLMENTS is mutating, trigger/function may not see it>>.
This means Oracle does not allow a row-level trigger to read the same table that the statement is currently changing.
While INSERT ... SELECT is running, the table is still being changed, so a query inside the trigger may return a different result for each row. The statement-level trigger solves this problem because it runs once, after the whole statement has finished and the table is stable. Then, one GROUP BY and HAVING query can check all the courses at once.

**Question 2 (Phase 5): ALTER TRIGGER is DDL.**
Oracle commits the current transaction before and after every DDL statement. This means that any uncommitted changes in my session are saved permanently when ALTER TRIGGER runs, and they can no longer be rolled back. The Go-Live test needs one transaction that ends with ROLLBACK to restore the original data. If it contained ALTER TRIGGER, everything before it would be committed, and the final ROLLBACK would not restore the data. That is why trigger management is in a separate script (07), where there are no pending changes when ALTER TRIGGER runs.

**Question 3 (Phase 5): which checks in registrar_pkg have become redundant?**
The checks for 'STUDENT NOT ACTIVE' (R3), 'COURSE FULL' (R4) and 'GPA TOO LOW' (R11) in can_enroll are now also handled by the triggers. The checks 'STUDENT NOT FOUND', 'COURSE NOT FOUND' and 'ALREADY ENROLLED' are not handled by the triggers (the foreign keys cover the first two). I would keep them. The procedure reports problems using a message in an OUT parameter and writes ENROLL_REJECTED in the log (R8). However, a trigger raises an error, which stops the program and does not write anything to the log. Checking first also avoids trying to insert a row that will later be rejected. The triggers remain the final protection for anyone who does not use the module. To avoid having the same rules in two places, both use the same constants.

## 6. Lessons learned
- Triggers enforce rules no matter how the data is changed, even when using plain SQL in SQL Developer.
- :OLD and :NEW, the WHEN clause and the predicates INSERTING, UPDATING and DELETING allow one trigger to handle several cases.
- A row-level trigger cannot read its own table (ORA-04091), so rules that need to check other rows belong in a statement-level trigger.
- One statement can run several triggers, and their order is important.
- ALTER TRIGGER is DDL and commits changes; ROLLBACK does not restore package variables or undo DDL.
- Git: I work on my own branch, commit one phase at a time, push, and check my branch on GitHub.

## 7. Challenges
- Setting up Git on a new laptop, getting "Connection was reset" while cloning, and having my Desktop folder inside OneDrive.
- A new branch starts as a copy of main, so I removed other students' files before pushing.
- Errors while writing the triggers: <<paste the real ORA- or PLS- errors you got and how you fixed them, or write "none">>.
- Differences between my Go-Live results and the expected ones: <<write them, or "none">>.

## 8. What I can do if I have more time
- Add triggers for the other tables (courses and students audit).
- Put the status names in the constants package so no text value remains.
- Add more tests with several rows in one statement.