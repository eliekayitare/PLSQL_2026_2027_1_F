# Student Name: Nadia Niyompano
# Studentid: 29124
# Branch: 29124_Nadia_Niyompano_assignment6
# Coursename & code: Database development PLSQL & INSY8311

# Registrar Data Protection – Assignment 6 (Triggers)

## 1. Project Overview
Assignment 6 extends the Registrar Module from the earlier PL/SQL assignments by using database triggers. The triggers enforce important rules even when users change `STUDENTS`, `COURSES` or `ENROLLMENTS` directly with SQL.

The project uses the existing `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES` and `DEPARTMENTS` tables, reuses `reg_util_pkg` and `report_pkg` from Assignment 5, creates `trg_support_pkg`, and creates the `ENROLLMENT_AUDIT` table and its sequence.

## 2. Project Structure
The `Assignment6` folder should contain:


* `01_setup_and_baseline.sql`: Creates the audit table and sequence and runs the three baseline queries. 
* `02_trg_support_pkg.sql`: Creates the shared error-handling and maintenance-mode package. 
* `03_validation_triggers.sql` : Creates the BEFORE row-level validation triggers. 
* `04_audit_cascade_triggers.sql`: Creates audit, cascade, capacity and maintenance triggers. 
* `05_report_pkg_audit.sql`: Recreates `report_pkg` with the `audit_report` procedure. 
* `06_go_live_test.sql`: Runs the plain-SQL Go-Live tests G1–G18 and verifies rollback. 
* `07_trigger_management.sql`: Lists, disables, enables and verifies trigger objects. 
* `README.md`: Explains the design, execution order and test process. 
* `<branch_name>.pdf`: Contains the project report, code, screenshots and actual results. 

Run the scripts in numerical order in the lecturer's lab schema. The Assignment 5 packages `reg_util_pkg` and `report_pkg` must exist and compile before the Assignment 6 scripts that use them.

## 3. Database Rules
The triggers enforce the following rules:


| R1 | Normalize student names and e-mails, validate e-mail and status, default missing status to Active. | -20101 |
| R2 | Default a new enrollment date to today and status to Active. | — |
| R3 | Only Active students may enroll. | -20102 |
| R4 | Active enrollments cannot exceed course capacity. | -20103 |
| R5 | Validate and round scores; derive the letter grade from the score. | -20104 |
| R6 | Prevent changing a grade without changing the score. | -20105 |
| R7 | Audit every enrollment insert, update and delete. | — |
| R8 | Drop Active enrollments when a student stops being Active. | — |
| R9 | Protect courses that have enrollments and prevent capacity below current Active enrollment count. | -20106 / -20107 |
| R10 | Block enrollment changes during maintenance mode. | -20108 |
| R11 | Require GPA of at least 3.0 for 500-level courses. | -20109 |

## 4. Package Dependencies
1. `reg_util_pkg` from Assignment 5 supplies `round_score` and `letter_grade`.
2. `trg_support_pkg` supplies the error-code constants, `raise_error`, `set_maintenance_mode` and `is_maintenance_mode`.
3. The validation and protection triggers call `trg_support_pkg` and reuse `reg_util_pkg`.
4. `trg_enrollments_audit` writes to `ENROLLMENT_AUDIT`.
5. `trg_students_status_cascade` updates `ENROLLMENTS`, which causes the relevant enrollment triggers to fire.
6. `report_pkg.audit_report` reads the audit table and displays the recorded changes.

Check actual dependencies in the schema with `USER_DEPENDENCIES`.

## 5. How the Triggers Work Together
### 5.1 INSERT on ENROLLMENTS
For an INSERT statement on `ENROLLMENTS`, the statement-level maintenance trigger checks whether maintenance mode is enabled. If maintenance mode is on, the statement is rejected before row processing.

For each inserted row, the BEFORE row triggers fill missing date/status values, check that the student is Active, check the GPA requirement for a 500-level course, validate and round the score, and derive the grade. If the row is inserted successfully, the AFTER row audit trigger records the inserted values. After all rows have been processed, the AFTER STATEMENT capacity trigger checks the final Active enrollment counts against course capacity. If a course is over capacity, it raises the course-full error and the statement is undone.

The exact relative firing order of multiple triggers with the same timing and level should not be assumed unless explicitly controlled. The important design sequence is statement-level maintenance check, row-level validation, row-level audit after each successful row, and statement-level capacity verification after row processing.

### 5.2 UPDATE and DELETE
For UPDATE and DELETE statements, the maintenance trigger first checks the maintenance flag. Row-level validation triggers apply where their event definitions match. The audit trigger records each affected enrollment with OLD and NEW values. For a student status change from Active to another status, the student cascade trigger changes that student's Active enrollments to Dropped; those updates also activate the applicable ENROLLMENTS triggers.

## 6. Statement-Level Capacity Check (README Question 1)
A row-level trigger that queries `ENROLLMENTS` while the same table is being modified can cause ORA-04091, the mutating-table error. During a multi-row statement such as `INSERT ... SELECT`, Oracle is still processing rows, so a row trigger cannot safely query the changing table to determine the final count.

The `AFTER STATEMENT` capacity trigger runs after row processing has completed. It can query the resulting enrollment data using `GROUP BY` and `HAVING`, identify a course whose Active count exceeds `max_students`, and raise the course-full error. The statement-level check therefore evaluates the final statement result without querying the mutating table from a row-level trigger.

**My test and observation:** [Describe the INSERT ... SELECT test you actually ran, the error displayed, and attach or reference your screenshot.]

## 7. DDL and Transaction Control (README Question 2)
`ALTER TRIGGER` is a Data Definition Language (DDL) statement because it changes a database object's definition or enabled state. Oracle performs implicit commits around DDL. This means uncommitted work in the current session can be committed when an `ALTER TRIGGER` statement is executed.

Trigger management is therefore kept separate from `06_go_live_test.sql`. The Go-Live script must run its data tests in one transaction, call `report_pkg.audit_report`, and then roll back. Disabling or enabling a trigger inside that test transaction could commit the test data before the intended rollback.

## 8. Redundant Checks in registrar_pkg (README Question 3)
The checks for Active student status (R3), course capacity (R4), and the GPA requirement for 500-level courses (R11) are now enforced by triggers. If `registrar_pkg` performs the same checks, they are duplicated for calls made through that package.

They may be retained in `registrar_pkg` to provide earlier and more user-friendly feedback before the SQL statement reaches the database trigger. The triggers should remain the final enforcement layer because direct SQL statements and other applications can bypass `registrar_pkg`. The final report should state whether these checks were retained or removed in the actual implementation.

## 9. Audit Report
The `report_pkg.audit_report(p_since)` procedure uses an explicit outer cursor to find distinct enrollments with audit records since the requested timestamp. A parameterized inner cursor FOR loop retrieves each enrollment's audit rows in order. The report displays the student name, course code, action, old and new values, user and timestamp. CASE expressions count INSERT, UPDATE and DELETE actions.

**Observed output:** [Insert a short sample from your own database and attach a screenshot.]

## 10. Go-Live Testing
The Go-Live script must use plain SQL `INSERT`, `UPDATE` and `DELETE` statements rather than registrar package procedures. Each test should be isolated in its own inner PL/SQL block. When an error is expected, the handler should compare `SQLCODE` with the appropriate `trg_support_pkg` constant and print `PASS` only when it matches. Unexpected results should print `FAIL` with `SQLERRM`.

| Test | Expected result | Actual result |
|---|---|---|
| G1 | 71 rows updated; grade mismatch query returns 0 rows. | [Record actual output] |
| G2 | Student stored as Jane / Doe / jane.doe@email.com / Active. | [Record actual output] |
| G3 | -20101 invalid student. | [Record actual output] |
| G4 | -20101 invalid student. | [Record actual output] |
| G5 | Enrollment inserted with today's date and Active status. | [Record actual output] |
| G6 | -20109 GPA too low. | [Record actual output] |
| G7 | 1 enrollment changed to Dropped. | [Record actual output] |
| G8 | -20102 student not Active. | [Record actual output] |
| G9 | Course 115 capacity changed to 3. | [Record actual output] |
| G10 | -20103 course full; insert undone. | [Record actual output] |
| G11 | -20107 capacity too low. | [Record actual output] |
| G12 | Score stored as 87.5 and grade B. | [Record actual output] |
| G13 | -20104 invalid score. | [Record actual output] |
| G14 | -20105 grade change rejected. | [Record actual output] |
| G15 | -20106 course in use. | [Record actual output] |
| G16 | -20108 maintenance mode. | [Record actual output] |
| G17 | Audit counts I = 1, U = 73, D = 0. | [Record actual output] |
| G18 | After rollback: 75 enrollments, 50 students, course 115 restored to 35 seats, no audit rows. | [Record actual output] |

Find required IDs using SQL rather than guessing. Run all tests in one transaction, call the audit report before the end, roll back, and verify the original state with SQL. Explain any difference between expected and actual results.

## 11. Trigger Management
The management script should:
1. List triggers from `USER_TRIGGERS`, including table name, trigger type, triggering event and status.
2. Disable `trg_enrollments_audit`.
3. Run `UPDATE enrollments SET score = score WHERE enrollment_id = 1`.
4. Query `ENROLLMENT_AUDIT` to show that no audit row was written for the disabled trigger test.
5. Roll back and enable `trg_enrollments_audit` again.
6. Verify that every trigger and the package are VALID and ENABLED.
7. Run the three Phase 0 baseline queries again and compare them with the initial results.

**Observed management output:** [Record your actual results and include screenshots.]

## 12. Lessons Learned
- BEFORE trigger:Fires before the change is saved. You can still modify the data.
 and AFTER trigger:Fires after the change is made. Useful for logging and cascading.

- row-level trigger:Fires once for every row affected. Requires FOR EACH ROW.
and statement-level trigger:Fires once per statement, however many rows. No FOR EACH ROW.
- `:OLD`: uses UPDATE AND DELETE and `:NEW`:uses INSERT AND UPDATE .
- How `INSERTING`, `UPDATING` and `DELETING` identify the triggering event: using :OLD and :NEW.
- Why a row-level trigger must not query its mutating table:because Best for validating each row, modifying data and auditing row by row and must include FOR EACH ROW.

- How audit trails support accountability: it must use USER,SYSDATE,SYSTIMESTAMP.
- How DDL statements affect transaction control: Fires when A CREATE, ALTER or DROP statement is executed. common use: Logging changes to the database schema.

## 13. Challenges Faced
I have challenged on go_live test and also on the difference btn before and after at the same time.
Alsoi challenged by using inserting,deleting,updating at the same time and use DDL triggers.



