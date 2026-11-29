
## 1. What is in the folder

The folder has seven SQL scripts, this README and the PDF report. Script 01 is Phase 0: it creates ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ and runs the three baseline queries. Script 02 is Phase 1 and creates trg_support_pkg. Script 03 is Phase 2 and creates the four BEFORE row triggers. Script 04 is Phase 3 and creates the audit, cascade, capacity and maintenance triggers. Script 05 is Phase 4 and re-creates report_pkg with the new audit_report procedure added. Script 06 is the Go-Live test of Phase 5, run in one transaction and ended with a ROLLBACK. Script 07 is the trigger management script of Phase 5. The scripts must be run in the order of their numbers, and the PDF report is named after my branch.

## 2. Phase 0 baseline

I ran the three baseline queries before writing any trigger. The grade mismatch query returned 13 rows, the capacity query returned no rows, and the formatting query returned no rows. The 13 mismatches are all scores close to a boundary, for example 89.5 stored as A and 78.5 stored as B, so the stored grade is one level too high. The capacity problem and the formatting problem do not exist in my data, so only the grades needed correcting. I also found that my database has no foreign keys on ENROLLMENTS, although the brief says it has them. I explain how I handled that in the design decisions.

## 3. How the triggers work together

Two packages support the triggers. trg_support_pkg holds the nine error codes, the raise_error procedure that builds every message in the same format, and the maintenance flag. reg_util_pkg from Assignment 5 gives the letter grade and the rounding. The triggers never type an error number, they always call trg_support_pkg.raise_error with a constant.

On STUDENTS, trg_students_validate cleans the names and the e-mail and checks the status before the row is stored. When a student changes from Active to another status, trg_students_status_cascade sets that student's Active enrollments to Dropped. On COURSES, trg_courses_protect refuses to delete a course that has enrollments and refuses a capacity that is lower than the number of Active enrollments. On ENROLLMENTS, five triggers work together: trg_enrollments_maintenance, trg_enrollments_before_insert, trg_enrollments_score, trg_enrollments_audit and trg_enrollments_capacity.

For an INSERT on ENROLLMENTS the order is the following. First the BEFORE statement trigger trg_enrollments_maintenance runs once and stops the whole statement if maintenance mode is on. Then, for each row, the BEFORE row triggers run: trg_enrollments_before_insert fills the date and the status and checks the student and the GPA rule, and trg_enrollments_score checks the score, rounds it and sets the grade. Oracle does not guarantee the order of two triggers of the same kind, and my two row triggers do not depend on each other, so this is safe. After the row is stored, the AFTER row trigger trg_enrollments_audit writes the audit row. After the whole statement has finished, the AFTER statement trigger trg_enrollments_capacity runs one GROUP BY and HAVING query and stops the statement if a course has more Active enrollments than seats. When an error is raised at any step, Oracle undoes the whole statement, including the audit rows it already wrote.

The cascade has a chain effect. When I suspend a student, the cascade trigger updates the enrollments of that student, and those updates fire the maintenance, audit and capacity triggers again. So the audit table also records the Dropped changes, and the cascade is blocked while maintenance mode is on. In the Go-Live test this is visible in the audit report: the enrollment of student 1049 has one update line from G1 and a second one from the cascade of G7.

## 4. Design decisions

I kept every trigger short and moved the shared work into packages. The minimum GPA of 3.0 and the 500 to 599 range of advanced courses are named constants inside trg_enrollments_before_insert, and the level of a course is read from the number in its course code, so CS501 is advanced and MATH101 is not.

My database has no foreign keys on ENROLLMENTS, so nothing rejects an unknown student. Because trg_enrollments_before_insert has to look up the student, I catch NO_DATA_FOUND there and raise the invalid student error -20101 with a clear message instead of an ORA-01403. I did not add a check for an unknown course, because there is no error code for it in the rules table and the brief says not to repeat the foreign key check. This is something I would ask the lecturer about.

For rule R6 I used the UPDATING predicates and also compared the old and new values. A grade change is rejected when the statement updates GRADE but not SCORE, and also when both are in the statement but the score did not change and the grade did. When the score changes, the grade is always replaced by the value from reg_util_pkg.letter_grade, so it cannot be wrong. An UPDATE with score = score is allowed and it corrects a wrong grade, which is how G1 repairs the 13 mismatches.

A NULL e-mail is allowed because the column is nullable, and R1 only asks that an e-mail that exists must be valid. The status is cleaned with TRIM and INITCAP before it is compared with the four allowed values.

The audit table stores TIMESTAMP values from SYSTIMESTAMP. The database time is UTC and Kigali is two hours ahead, so the times in the audit report are two hours behind my watch.

Four triggers with the same names as the lecturer's list were already in my schema when I started Phase 2. I had taken them from another chat and they were not written against this brief, and one of them called functions that do not exist in trg_support_pkg. I did not build on them. I wrote all four again from the brief, with the required headers, and replaced them with CREATE OR REPLACE, then tested each one.

## 5. Question 1: the capacity check inside the BEFORE row trigger

As the brief asked, I first tried to put rule R4 inside a BEFORE INSERT row trigger. I used a separate trigger called trg_q1_capacity_experiment, with the same timing and level as trg_enrollments_before_insert, so my working trigger stayed intact, and I dropped it after the test. The trigger counted the Active enrollments of the course in ENROLLMENTS and compared the count with max_students. I tested it with an INSERT ... SELECT that inserts two students into course 115, and Oracle stopped with ORA-04091: table RECTURER.ENROLLMENTS is mutating, trigger/function may not see it. The error pointed at line 5 of the trigger, which is the query on ENROLLMENTS. After the ROLLBACK there were 75 enrollments and the experiment trigger was dropped. The screenshot of this error is in the PDF report.

This error means that Oracle does not let a row trigger read the table that the statement is in the middle of changing. At that moment some rows are inserted and others are not, so a query in the trigger would see a half finished table and the answer would depend on the order of the rows. Oracle refuses to give an unreliable answer and raises the error.

The statement level trigger solves the problem because it runs AFTER the whole INSERT or UPDATE has finished. At that point the table is no longer being changed, so the trigger can run one GROUP BY and HAVING query over all the rows and see the final count of every course. If one course is over its limit, trg_support_pkg.raise_error raises -20103 and Oracle undoes the whole statement. I confirmed this in the Go-Live test. In G10 the INSERT into course 115 was refused by trg_enrollments_capacity with the error -20103 and the message "ENG101 has 4 of 3 seats taken", and no enrollment of student 1020 was left in the course, so Oracle had undone the whole statement.

## 6. Question 2: ALTER TRIGGER is a DDL statement

DDL statements such as ALTER TRIGGER commit the current transaction before and after they run. So if I had changes that were not committed and I ran ALTER TRIGGER DISABLE, my changes would be committed at that moment and I could not roll them back any more. This is the reason why trigger management is kept out of the Go-Live test: that test runs in one transaction and must end with a ROLLBACK that brings the data back to its original state. A single ALTER TRIGGER in the middle would commit the test data and the ROLLBACK would have nothing to undo. In script 07 I run the DISABLE first, then the UPDATE, then the ROLLBACK and then the ENABLE, so there is never anything uncommitted when a DDL statement runs.

## 7. Question 3: checks in registrar_pkg that are now redundant

The enrollment check of registrar_pkg (can_enroll) tests that the student is Active (R3), that the course still has seats (R4) and that the GPA is high enough for a 500-level course (R11). Now the triggers enforce the same three rules for every INSERT, so these checks are redundant as a protection of the data. I would still keep them. The checks in the package give the caller a clear message, count the rejection and write it in REGISTRAR_LOG before anything is attempted. Without them, every refused enrollment would arrive as an exception from a trigger and would not be logged or counted by the package. The triggers are the safety net for people who bypass the module, and the package checks are the friendly front door, so the two layers do different jobs. The price is that the same rule exists in two places, so when a rule changes I must change both places. The GPA limit and the advanced level are constants in reg_constants_pkg for the package, and in the trigger they are local constants, so a better design would let the trigger read them from the package too.

## 8. Go-Live test results

I ran the Go-Live test in one transaction and every test used plain SQL, not the registrar_pkg procedures. Before the test there were 75 enrollments, 50 students, 35 seats in course 115 and 0 audit rows.

G1 updated 72 rows, not 71, because my database has 72 enrollments with a score. The grade mismatch query then returned 0 rows, so all 13 wrong grades were corrected by the trigger. G2 stored the student as Jane / Doe / jane.doe@email.com / Active. G3 and G4 raised -20101, one for the e-mail without the at sign and one for the status Expelled. G5 inserted an enrollment with today's date, 2026-11-29, and the status Active. G6 raised -20109 with the message "GPA 2.7 is below 3.0 for CS501". G7 set one enrollment of student 1049 to Dropped, and the cascade trigger printed the count. G8 raised -20102 because student 1049 is now Suspended. G9 was allowed. G10 raised -20103 with the message "ENG101 has 4 of 3 seats taken" and the insert was undone. G11 raised -20107 because the course has 3 Active enrollments. G12 stored 87.3 as 87.5 with grade B. G13 raised -20104, G14 raised -20105, G15 raised -20106 and G16 raised -20108 with maintenance mode switched on and off again around the DELETE.

G17 gave I = 1, U = 74, D = 0, and the expected result was U = 73. This is the only difference. The brief assumes 71 enrollments with a score, and my database has 72, so the updates are 72 from G1, 1 from the cascade in G7 and 1 from G12. The audit report that ran before the ROLLBACK agrees with this and reported 1 insert, 74 updates and 0 deletes. In the same way, in Assignment 5 my database gave 15 for one test where the brief expected 14. I did not change the test to force the expected number, because the difference comes from the data and not from the triggers.

After the ROLLBACK I proved with SQL that the data was back to its original state: 75 enrollments, 50 students, 35 seats in course 115, 0 audit rows and student 1049 Active again, so G18 passed.

## 9. Phase 4 audit report

The procedure report_pkg.audit_report uses an explicit outer cursor with OPEN, FETCH and CLOSE over the distinct enrollments that have audit rows since p_since, and an inner cursor with the parameter p_enrollment_id in a cursor FOR loop over their audit rows in the order they happened. The totals are counted with a CASE inside the loop.

In my test, the first call with an empty audit trail printed only the heading and "Reported: 0 insert(s), 0 update(s), 0 delete(s)". Then I ran an update with score = score on enrollments 2 and 16, changed the score of enrollment 16 to 95 and deleted enrollment 75. The second report listed the three enrollments with their student and course. Enrollment 16 had two lines in the order they happened, first grade A to B and then B to A, and enrollment 75 had a D line. The totals were 0 inserts, 3 updates and 1 delete, and after the ROLLBACK the audit table had 0 rows and there were 75 enrollments. The times are two hours behind my watch because the database time is UTC.

## 10. Trigger management

My script 07 listed eight triggers, all ENABLED. I disabled trg_enrollments_audit, updated enrollment 1 and counted the audit rows for it: 0 before and 0 after, so the disabled trigger wrote nothing. Then I rolled back, enabled the trigger again and checked that trg_support_pkg, its body and all eight triggers are VALID and ENABLED. The three baseline queries gave 13, 0 and 0 rows, the same as at the start, because the Go-Live ROLLBACK undid the grade corrections.

## 11. Lessons learned and challenges

The first surprise was that my database has no foreign keys, so I had to catch an unknown student myself in trg_enrollments_before_insert. The second was the mutating table error ORA-04091 when I tried to check the capacity inside a row trigger. It taught me that a rule about other rows of the same table belongs in a statement level trigger. I also found four triggers in my schema that I had taken from another chat. They did not match the brief and one of them called functions that do not exist, so I replaced all four with versions I wrote from the brief and tested one by one.

The Go-Live test showed that my data has 72 scored enrollments and not 71, so G17 gave 74 updates and not 73. I explained this difference instead of changing the test. I also learned that the maintenance flag is a package variable, which is session memory and is not undone by a ROLLBACK, that ALTER TRIGGER commits the transaction, and that the cascade trigger makes the enrollment triggers fire again, which is why the audit table also shows the Dropped changes. Working in small steps, running every script and reading the output before going on, helped me find each problem in the phase where it appeared.
