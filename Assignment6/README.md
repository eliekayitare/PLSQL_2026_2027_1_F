# Assignment 6 – Guarding the Registrar Data (Triggers)

**Student:** Umuhire Sangwa Thania  
**Student ID:** 29314  
**University:** Adventist University of Central Africa (AUCA)  
**Department:** Information Technology  
**Course:** INSY 8311 – Database Development with PL/SQL  
**Branch:** `29314_umuhire_sangwa_thania_assignment6`

## 1. Introduction

In the previous assignments, I worked on the Registrar Module using procedures, functions and packages. However, users could still change information directly in the database without using those procedures.

In this assignment, I implemented triggers to protect student, course and enrollment information automatically. I also created an audit system to keep track of enrollment changes.

## 2. Project objectives

- Validate student information automatically.
- Prevent invalid enrollments.
- Control course capacity.
- Calculate letter grades automatically.
- Record enrollment changes in an audit table.
- Automatically drop enrollments when a student becomes inactive.
- Prevent enrollment changes during maintenance mode.

## 3. Project structure

```
Assignment6/
    01_setup_and_baseline.sql
    02_trg_support_pkg.sql
    03_validation_triggers.sql
    04_audit_cascade_triggers.sql
    05_report_pkg_audit.sql
    06_go_live_test.sql
    07_trigger_management.sql
    README.md
    29314_umuhire_sangwa_thania_assignment6.pdf
```

## 4. How to run the project

Open Oracle SQL Developer and connect to the lecturer schema in XEPDB1. The lab database and the required Assignment 5 packages must already be available.

Execute the numbered SQL scripts in order from 01 to 07 using F5.

The Go-Live test should be executed only once per test transaction. Do not commit its temporary changes because the script rolls them back at the end.

## 5. Phase 0 – Setup and baseline

I created the `enrollment_audit` table and the `enrollment_audit_seq` sequence.

Before implementing the triggers, I checked the existing database.

| Baseline check | Result |
|---|---:|
| Students | 50 |
| Courses | 15 |
| Enrollments | 75 |
| Grade mismatches | 13 |
| Capacity violations | 0 |
| Student formatting issues | 0 |
| Audit records | 0 |

The baseline showed that some existing letter grades did not match their scores.

## 6. Phase 1 – Trigger support package

I created `trg_support_pkg` to manage shared error codes, error messages and maintenance mode.

The package contains the following error codes:

| Error code | Description |
|---|---|
| -20101 | Invalid student information |
| -20102 | Student is not active |
| -20103 | Course is full |
| -20104 | Invalid score |
| -20105 | Direct grade modification |
| -20106 | Course has enrollments |
| -20107 | Course capacity is too low |
| -20108 | Maintenance mode is active |
| -20109 | Student GPA is too low |

Using one package for error handling helped me avoid repeating the same error messages inside different triggers.

The maintenance mode variable is private and can be controlled using the public package routines. Its value belongs to the current database session.

## 7. Phases 2 and 3 – Trigger implementation

I implemented eight triggers to enforce the eleven business rules.

| Trigger | Timing and level | Rules |
|---|---|---|
| trg_students_validate | BEFORE ROW | R1 |
| trg_enrollments_before_insert | BEFORE ROW | R2, R3, R11 |
| trg_enrollments_score | BEFORE ROW | R5, R6 |
| trg_courses_protect | BEFORE ROW | R9 |
| trg_enrollments_audit | AFTER ROW | R7 |
| trg_students_status_cascade | AFTER ROW | R8 |
| trg_enrollments_capacity | AFTER STATEMENT | R4 |
| trg_enrollments_maintenance | BEFORE STATEMENT | R10 |

### How the triggers work together

The student validation trigger formats student names and emails and checks valid statuses.

The enrollment validation trigger provides default values and checks student status and GPA before an enrollment is inserted.

The score trigger validates and rounds scores and calculates the corresponding letter grade using the existing utility package.

The audit trigger records enrollment changes, while the cascade trigger automatically drops active enrollments when a student changes from Active to a non-active status.

The capacity trigger checks whether a course has exceeded its allowed number of active enrollments. The maintenance trigger blocks enrollment changes when maintenance mode is enabled.

### Trigger firing order during an enrollment INSERT

1. `trg_enrollments_maintenance` executes before the statement and checks maintenance mode.
2. `trg_enrollments_before_insert` and `trg_enrollments_score` execute before each row is inserted. Their relative order is not guaranteed unless explicitly defined.
3. Oracle inserts the enrollment row.
4. `trg_enrollments_audit` executes after each inserted row and records the change.
5. `trg_enrollments_capacity` executes after the statement and checks course capacity.

If a trigger raises an error, the statement fails and its changes, including related audit records, are rolled back.

## 8. Phase 4 – Audit report

I added the `audit_report` procedure to the existing `report_pkg` package.

The report uses an explicit cursor to retrieve enrollments with audit records and a parameterized cursor to display their individual changes.

It displays student names, course codes, old and new values, the user who made the change and the time of the change.

It also displays the total number of inserts, updates and deletes.

During testing, enrollment 5 was updated from a score of 80 to 87.5. The report successfully displayed the change and showed one update.

## 9. Phase 5 – Go-Live integration testing

I tested the business rules using direct SQL statements instead of calling the Registrar procedures.

| Test | Actual result | Status |
|---|---|---|
| G1 | 71 rows updated; zero grade mismatches | PASS |
| G2 | Jane Doe, lowercase email and Active status | PASS |
| G3 | Invalid email rejected with -20101 | PASS |
| G4 | Invalid student status rejected with -20101 | PASS |
| G5 | Enrollment 76 created with default date and status | PASS |
| G6 | Low GPA rejected with -20109 | PASS |
| G7 | Student suspended and one enrollment dropped | PASS |
| G8 | Suspended student rejected with -20102 | PASS |
| G9 | Course capacity reduced to 3 | PASS |
| G10 | Full course enrollment rejected with -20103 | PASS |
| G11 | Invalid capacity reduction rejected with -20107 | PASS |
| G12 | Score 87.3 rounded to 87.5 with grade B | PASS |
| G13 | Invalid score rejected with -20104 | PASS |
| G14 | Direct grade modification rejected with -20105 | PASS |
| G15 | Course deletion rejected with -20106 | PASS |
| G16 | Maintenance mode blocked deletion with -20108 | PASS |
| G17 | 1 insert, 73 updates and 0 deletes | PASS |
| G18 | Original database restored | PASS |

All 18 tests passed during the final complete execution.

### Final audit results

| Action | Total |
|---|---:|
| Inserts | 1 |
| Updates | 73 |
| Deletes | 0 |
| Total audit records | 74 |

After the final rollback, the audit table returned to zero records.

## 10. Trigger management

I tested how triggers can be disabled and enabled.

First, I listed all eight triggers. I disabled the enrollment audit trigger and updated enrollment 1. The update was successful, but no audit record was generated.

I rolled back the update before enabling the trigger again.

The final verification showed that all eight triggers were VALID and ENABLED, with no trigger compilation errors.

## 11. Required design questions

### Question 1: Why does a row-level capacity check cause a mutating-table error?

A row-level trigger cannot query the same table that is currently being modified.

To demonstrate this problem, I created a temporary trigger named `trg_mutating_demo` that queried the enrollments table during an insert.

Oracle returned ORA-04091, which confirmed the mutating-table problem.

I removed the temporary trigger and used the statement-level capacity trigger instead. This allows the capacity check to execute after the enrollment statement has finished modifying the rows.

### Question 2: Why should trigger management be separated from the Go-Live test?

Commands such as `ALTER TRIGGER` are DDL statements. Oracle performs an implicit commit when executing DDL.

If I disable or enable a trigger while the Go-Live test has uncommitted changes, those changes could become permanent.

For this reason, I completed the Go-Live rollback before starting trigger management. I also rolled back the temporary enrollment update before enabling the audit trigger again.

### Question 3: Which checks in registrar_pkg are now redundant?

The student status, course capacity and GPA checks in the Registrar enrollment procedure are also enforced by the new triggers.

These checks correspond to R3, R4 and R11.

I would keep the procedure checks because they can provide useful messages to users before attempting an enrollment. The triggers provide additional protection when someone changes the tables directly.

## 12. Design decisions

I used BEFORE triggers for validation because invalid information should be rejected before it is stored.

I used an AFTER row trigger for auditing because it can record the old and new values of enrollment changes.

I used a statement-level trigger for capacity validation to avoid the mutating-table problem.

I reused the existing `reg_util_pkg` functions for score rounding and grade calculation instead of repeating the same logic.

I avoided COMMIT and ROLLBACK inside triggers so that the calling transaction remains responsible for saving or undoing changes.

## 13. Challenges faced

One challenge was understanding the difference between row-level and statement-level triggers. The mutating-table error helped me understand why some rules must be checked after the statement.

Another challenge was adding the audit report to the existing package without removing its previous functionality.

During the first Go-Live test, I executed the grade normalization query twice. This produced 71 additional audit records. I checked the audit timestamps, identified the repeated execution and rolled back the changes.

After running the complete script once, the audit counts matched the expected results.

## 14. Lessons learned

Through this assignment, I learned how triggers can protect a database even when users execute SQL statements directly.

I also learned how to use OLD and NEW values, shared error handling, row-level and statement-level triggers, audit trails and cascading updates.

Testing helped me understand the importance of transaction control, savepoints and the implicit commits caused by DDL statements.

## 15. Final database verification

| Verification | Final result |
|---|---:|
| Students | 50 |
| Courses | 15 |
| Enrollments | 75 |
| Audit records | 0 |
| Original grade mismatches | 13 |
| Capacity violations | 0 |
| Student formatting issues | 0 |
| Course 115 capacity | 35 |
| Valid triggers | 8 |
| Enabled triggers | 8 |
| Trigger compilation errors | 0 |

Student 1049 was also restored to Active status.

The original grade mismatches returned because the temporary normalization changes were rolled back.

## 16. Conclusion

This assignment helped me understand how database triggers can improve data integrity and protect important business rules.

I successfully implemented eight triggers, a support package and an audit report. All 18 Go-Live tests passed during the final execution, and the original database was restored after testing.

The Registrar Module is now better protected against invalid changes made directly through SQL statements.