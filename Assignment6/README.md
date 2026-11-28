# Assignment 6 - Guarding the Registrar Data (Triggers)

Sharangabo Marvin Joseph
ID: 29729

Branch: 29729_marvin_sharangabo_assignment6


## 1. How to run the scripts
Connect as the lecturer user to XEPDB1. Run the scripts in this order:
1. 01_setup_and_baseline.sql - audit table, sequence and baseline queries
2. 02_trg_support_pkg.sql - error codes and maintenance mode
3. 03_validation_triggers.sql - BEFORE row triggers
4. 04_audit_cascade_triggers.sql - audit, cascade, capacity and maintenance triggers
5. 05_report_pkg_audit.sql - report_pkg with the audit report
6. 06_go_live_test.sql - Go-Live test (ends with ROLLBACK)
7. 07_trigger_management.sql - trigger management

## 2. Phase 0 - Setup and baseline
I made the table ENROLLMENT_AUDIT and the sequence ENROLLMENT_AUDIT_SEQ. The columns have the same types as the ENROLLMENTS table. At first I used CHAR(1) for the grade. Then I checked the ENROLLMENTS table and saw VARCHAR2(2), so I fixed it. I added drop blocks at the top, so I can run the script again without errors. The baseline queries gave 13 grade mismatches, 0 capacity problems and 0 formatting problems.

## 3. Phase 1 - trg_support_pkg
This package has nine error constants (-20101 to -20109). It also has the raise_error procedure and the maintenance mode code. The raise_error procedure takes the message text from a private function and adds the detail. The maintenance flag is private and starts as FALSE. My tests passed. The error codes matched the constants. Maintenance mode turned on and off. round_score(87.3) gave 87.5. letter_grade(87.5) gave B.

## 4. Phase 2 - Validation triggers
I wrote four BEFORE row triggers.
- trg_students_validate cleans names and e-mails and checks the status.
- trg_enrollments_before_insert sets the date and status. It stops students who are not Active. It also stops students with a low GPA from joining 500-level courses.
- trg_enrollments_score checks the score, rounds it and sets the grade from it.
- trg_courses_protect stops deleting a course that has enrollments. It also stops max_students from going too low.

I tested all four triggers in the Go-Live test (Phase 5). They gave the errors -20101, -20109, -20104, -20105, -20106 and -20107 as expected.

## 5. Phase 3 - Audit, cascade and statement triggers
- trg_enrollments_audit (AFTER row) saves an I, U or D row with the final values.
- trg_students_status_cascade uses a WHEN clause. When a student stops being Active, it sets their Active enrollments to Dropped.
- trg_enrollments_capacity (AFTER statement) gives error -20103 if a course has too many Active enrollments.
- trg_enrollments_maintenance (BEFORE statement) gives error -20108 when maintenance mode is on.

I also tested the capacity check inside a row trigger first. This gave a mutating table error. I explain it in Question 1.

## 6. Phase 4 - Audit report
I made report_pkg again with my four Assignment 5 routines unchanged. I added the procedure audit_report. It uses two cursors:
- an outer cursor with OPEN, FETCH and CLOSE for the enrollments
- an inner cursor with a parameter, in a cursor FOR loop, for the changes

It counts inserts, updates and deletes with a CASE. In my test I updated enrollment 16. The report showed one U line, and the grade changed from B to C. The totals were 0 inserts, 1 update and 0 deletes.

## 7. Phase 5 - Go-Live test and trigger management
The Go-Live test uses plain SQL on the tables. Each test is in its own block. All tests run in one transaction.
- G1 to G17 all passed. The results matched what I expected.
- G17 showed 1 insert, 73 updates and 0 deletes.
- After the ROLLBACK, G18 showed 75 enrollments, 50 students, course 115 back to 35 seats and 0 audit rows.

In the trigger management script I turned off the audit trigger and ran an update. No audit row was written. All 8 triggers and the package are VALID and ENABLED. I also ran the three baseline queries again at the end.

## 8. How the triggers work together
This is the order when I insert a row into ENROLLMENTS:
1. trg_enrollments_maintenance (BEFORE statement) checks maintenance mode.
2. trg_enrollments_before_insert and trg_enrollments_score (BEFORE row) run next. Oracle does not promise which one goes first.
3. The row is inserted.
4. trg_enrollments_audit (AFTER row) writes the audit row.
5. trg_enrollments_capacity (AFTER statement) checks the course capacity.

If a trigger gives an error, Oracle undoes the whole statement. This includes the audit row.

## 9. Question 1 - Mutating table and rule R4
I put the capacity check inside trg_enrollments_before_insert and tested it with an INSERT with a SELECT. I got the error ORA-04091: table is mutating, trigger may not see it. The screenshot of this error is in my PDF report.

This error means the trigger tried to read a table while that table was changing. A row trigger runs in the middle of the statement. At that moment the table is only half done. Oracle blocks the read, because the answer could be wrong.

A statement-level AFTER trigger runs one time, after all rows are done. The table is complete, so reading it is safe. That is why I put R4 in trg_enrollments_capacity.

## 10. Question 2 - ALTER TRIGGER is DDL
ALTER TRIGGER is a DDL statement. Oracle always does a COMMIT before and after a DDL statement. So all my unsaved changes become permanent. I cannot ROLLBACK after that.

The Go-Live test ends with a ROLLBACK to put the data back. If I used ALTER TRIGGER inside it, my test data would be saved by mistake. That is why trigger management is in a separate script. In that script, I put the ROLLBACK before the ALTER TRIGGER ENABLE.

## 11. Question 3 - Repeated checks in registrar_pkg
In registrar_pkg, the private function can_enroll checks six things. The triggers now also do three of them:
- The student must be Active. Now trg_enrollments_before_insert checks this (rule R3).
- The course must have seats left. Now trg_enrollments_capacity checks this (rule R4).
- A 500-level course needs a GPA of 3.0. Now trg_enrollments_before_insert checks this (rule R11).

I would keep these checks in the package. I would not remove them. When a check fails, the package gives a clear message like "Rejected: COURSE FULL" and writes the rejection to the log. If I removed the checks, the trigger would give an Oracle error instead. The enroll_student procedure has no error handler, so it would crash. The user would not get a friendly message, and the rejection would not be logged.

I still need the triggers. They protect the data when someone uses plain SQL and does not use the package. So the package gives good messages, and the triggers are the last safety net. The only cost is that the same rule is written in two places. If a rule changes, I must change it in both places.

## 12. Design decisions
- The audit trigger is AFTER row. It saves the final values, after the BEFORE triggers fixed the score and grade.
- Capacity (R4) and maintenance (R10) are statement triggers. This avoids the mutating table error. It also checks the rule one time for each statement.
- Every error goes through trg_support_pkg.raise_error with a constant. No trigger has an error number typed in.
- The 500-level check reads the number in the course code. It does not use fixed course names.
- The schema already had an old trigger called TRG_DISPLAY_OLD_DATA. It is not part of this assignment, so I disabled it. This way it cannot change my test results.

## 13. Lessons learned
I learned that triggers are very useful and needed on important tables. They catch every insert, change and delete, even when someone does not use the procedures. This helps keep the data correct and gives a record of who changed what. I think this is very important.

## 14. Challenges I faced
The hardest part for me is usually understanding what the question wants. Then I must work out which tables are needed for the task and which columns are affected. I also made one mistake with the grade type (CHAR(1) instead ofVARCHAR2(2)) and fixed it. Overall, I found the assignment understandable and doable.