 Name: Nurssah Ufitinema
Student ID: 29584
Course: INSY 8311 – Database Development with PL/SQL
Assignment: Assignment 6
1. Project Description

This project uses PL/SQL triggers to protect the Registrar database. The triggers validate student information, control enrollments, check scores, protect course capacity, and record database changes.

2. Project Files

01_setup_and_baseline.sql– Creates the audit table and sequence and runs baseline queries.
02_trg_support_pkg.sql – Creates the support package.
03_validation_triggers.sql – Creates the validation triggers.
04_audit_cascade_triggers.sql – Creates audit, cascade, capacity, and maintenance triggers.
05_report_pkg_audit.sql – Adds the audit report procedure.
06_go_live_test.sql – Tests the triggers using plain SQL.
07_trigger_management.sql – Tests trigger management and checks database objects.
README.md – Project information and explanations.
29584_nurssah_ufitinema_assignment6.pdf – Project report.

3. How the Triggers Work Together

The triggers protect the database automatically when users insert, update, or delete records.

Student triggers validate student information and update enrollments when a student's status changes.
Enrollment triggers check enrollment rules, scores, grades, course capacity, and maintenance mode.
The audit trigger records changes made to enrollments.
The course trigger protects courses from invalid changes.

Order of Triggers for an INSERT on ENROLLMENTS

1. TRG_ENROLLMENTS_MAINTENANCE runs before the statement.
2. TRG_ENROLLMENTS_BEFORE_INSERT and TRG_ENROLLMENTS_SCORE run before each row. Their relative order is not specified.
3. TRG_ENROLLMENTS_AUDIT runs after each row.
4. TRG_ENROLLMENTS_CAPACITY runs after the statement.

4. Design Decisions

I used row-level triggers to validate individual records and statement-level triggers to check rules involving multiple records.

I used TRG_SUPPORT_PKG to manage error messages and maintenance mode. I also reused functions from Assignment 5 to calculate grades and round scores.

The capacity trigger uses statement-level timing to avoid the mutating-table error.

5. Baseline Query Results

The three baseline queries returned:

Query  Rows returned 

 Grade mismatches 13 
Capacity check  0 
Formatting check 0

6. README Questions

 Question 1: Mutating Table Error

When I tested the capacity check inside a row-level trigger, Oracle returned ORA-04091. This happened because the trigger tried to read the ENROLLMENTS table while Oracle was changing it.

The statement-level trigger solves this problem because it checks the table after the statement has finished.

Question 2: ALTER TRIGGER

ALTER TRIGGER is a DDL statement. DDL statements cause an implicit COMMIT of pending changes in the session.

I kept trigger management separate from the Go-Live test because I did not want trigger changes to commit the Go-Live test transaction before its final ROLLBACK.

Question 3: Redundant Checks in REGISTRAR_PKG

The checks for active student status (R3), course capacity (R4), and GPA requirements for 500-level courses (R11) are now also enforced by database triggers.

I would keep these checks in REGISTRAR_PKG because they give users early feedback before the database operation reaches the triggers. The triggers provide an extra layer of protection when users bypass the package.

 7. Challenges

I faced the ORA-04091 mutating-table error and solved it using a statement-level trigger.
I encountered duplicate enrollment errors during testing and selected suitable students for the tests.
I tested disabling and enabling the audit trigger to confirm that it worked correctly.
The final baseline check found 13 grade mismatches.

8. Lessons Learned

I learned how to create and manage PL/SQL triggers, validate database records, record changes using audit tables, and handle database errors.

I also learned the difference between row-level and statement-level triggers and the importance of testing database rules.

 9. Testing Results

All Go-Live tests passed. After ROLLBACK, the database returned to its original state with 75 enrollments, 50 students, and zero audit records.

All eight triggers were ENABLED and VALID. The three packages and their package bodies were also VALID.

The final baseline checks found 13 grade mismatches, but no capacity or formatting problems.

10. Conclusion

The project helped me understand how PL/SQL triggers protect database data. I successfully created and tested the triggers and checked that the database rules worked correctly.