# Registrar Module 3.0: Triggers (Assignment 6)

**Author:** Nyakare Shania | **ID:** 29700
**Course:** INSY 8311 Database Development with PL/SQL

## Summary

In Assignment 4 I built the Registrar Module with procedures and functions, and in Assignment 5 I reorganised it into packages. Both only protect the data when people use them. Some staff still change STUDENTS and ENROLLMENTS directly in SQL Developer, so the data had wrong letter grades, e-mails in mixed case and no record of who changed what.

In this project the most important rules (R1 to R11) are enforced by **triggers**, so they hold however the data is changed. I added one package (`trg_support_pkg`) for the error codes and the maintenance mode, one audit table (`ENROLLMENT_AUDIT`), eight triggers and one new report (`report_pkg.audit_report`). A Go-Live test attacks the tables with plain SQL and a management script shows how the DBA controls the triggers.

## Prerequisites

Before running anything, make sure you have:

- Oracle Database 21c XE running locally, with the pluggable database **XEPDB1** open.
- Oracle SQL Developer (or VS Code with the Oracle SQL Developer extension).
- The starter tables STUDENTS, COURSES, ENROLLMENTS (75 rows), EMPLOYEES and DEPARTMENTS.
- The Assignment 5 packages `reg_constants_pkg`, `reg_util_pkg` and `report_pkg` already created and VALID. The triggers use them, and script 05 re-creates `report_pkg` with the new procedure.

## Database Connection

| Field | Value |
|---|---|
| Host | localhost |
| Port | 1521 |
| Service name | XEPDB1 |
| Username | lecturer |
| Password | the course password given by the lecturer |

## How to Run

1. Open a SQL worksheet and make sure the active connection is XEPDB1 as the `lecturer` user.
2. Run the scripts of the `Assignment6/` folder in this order, each one with **Run Script (F5)**:

```
01_setup_and_baseline.sql
02_trg_support_pkg.sql
03_validation_triggers.sql
04_audit_cascade_triggers.sql
05_report_pkg_audit.sql
06_go_live_test.sql
07_trigger_management.sql
```

The order matters: the triggers use `trg_support_pkg`, and the Go-Live test needs all the triggers and the audit report. Every script starts with `SET SERVEROUTPUT ON SIZE UNLIMITED;`.

**Note on the README question 1 experiment:** the test of a capacity check inside a row-level trigger is a commented block at the end of `04_audit_cascade_triggers.sql`, so the script runs without errors. To get the ORA-04091 error, remove the comment marks of that block, run it alone, take the screenshot, then put the comment marks back.

**Note on script 07:** it disables a trigger with `ALTER TRIGGER`, so run it only after the Go-Live test, never in the middle of it.

## Assumptions About the Schema

The scripts use these column names, taken from the starter tables:

| Table | Columns used |
|---|---|
| STUDENTS | student_id, first_name, last_name, email, gpa, status |
| COURSES | course_id, course_code, course_name, credits, department, max_students, semester |
| ENROLLMENTS | enrollment_id, student_id, course_id, enrollment_date, score, grade, status |

The audit columns take their data types from ENROLLMENTS (script 01 reads them from USER_TAB_COLUMNS). In the tests, new ids are found with `MAX(id) + 1`.

## Rules Enforced by the Triggers

| Rule | Description | Error | Trigger |
|---|---|---|---|
| R1 | Names trimmed and in proper case, e-mail in lower case with `@` and `.`, valid status, default Active | -20101 | trg_students_validate |
| R2 | New enrollment gets today's date and status Active | - | trg_enrollments_before_insert |
| R3 | Only Active students may enrol | -20102 | trg_enrollments_before_insert |
| R4 | Active enrollments of a course never exceed max_students | -20103 | trg_enrollments_capacity |
| R5 | Score from 0 to 100, rounded to 0.5, grade derived from the score | -20104 | trg_enrollments_score |
| R6 | A grade cannot change on its own | -20105 | trg_enrollments_score |
| R7 | Every INSERT, UPDATE and DELETE on ENROLLMENTS is audited | - | trg_enrollments_audit |
| R8 | A student who stops being Active gets all Active enrollments Dropped | - | trg_students_status_cascade |
| R9 | A course with enrollments cannot be deleted, max_students cannot go below the Active enrollments | -20106 / -20107 | trg_courses_protect |
| R10 | No INSERT, UPDATE or DELETE on ENROLLMENTS in maintenance mode | -20108 | trg_enrollments_maintenance |
| R11 | 500-level courses need a GPA of at least 3.0 | -20109 | trg_enrollments_before_insert |

## Module Organisation

### 01_setup_and_baseline.sql (Phase 0)

- Creates `ENROLLMENT_AUDIT` (audit_id, enrollment_id, student_id, course_id, action `I`/`U`/`D`, old and new status, score and grade, changed_by, changed_at) and `ENROLLMENT_AUDIT_SEQ`, only when they are missing.
- Three baseline queries, run before any trigger exists and run again in script 07:
  - **Grade mismatches:** graded enrollments whose stored grade is not the grade of the score (CASE).
  - **Capacity check:** courses with more Active enrollments than `max_students` (GROUP BY and HAVING).
  - **Formatting check:** students whose e-mail is not in lower case or whose names are not in proper case.

### 02_trg_support_pkg.sql (Phase 1)

- Nine error-code constants `c_err_...` (-20101 to -20109).
- `raise_error(p_code, p_detail)`: raises the error through `RAISE_APPLICATION_ERROR` with the standard message, for example `ORA-20103: Course is full: CS202 has 25 of 25 seats taken`. The standard text comes from a **private** function `error_text`.
- `set_maintenance_mode(p_on)` and `is_maintenance_mode`: the flag is a **private** package variable, FALSE at the start, so it changes only through the procedure.
- A test block calls `raise_error` with two different codes, each in its own inner block, and checks that SQLCODE equals the constant. A SELECT shows that `letter_grade` and `round_score` of Assignment 5 still return the right values.

### 03_validation_triggers.sql (Phase 2)

- `trg_students_validate` (BEFORE, row): cleans the names and the e-mail through `:NEW`, sets a missing status to Active, rejects a wrong e-mail or status with -20101.
- `trg_enrollments_before_insert` (BEFORE, row): fills the date and status, reads the student and the course code, rejects a student who is not Active (-20102) or a 500-level course with a GPA below 3.0 (-20109). It does not repeat the foreign key checks.
- `trg_enrollments_score` (BEFORE, row): uses `UPDATING('GRADE')` and `UPDATING('SCORE')` to reject a grade change alone (-20105), rejects a score outside the range (-20104), rounds the score with `reg_util_pkg.round_score` and sets the grade with `reg_util_pkg.letter_grade`.
- `trg_courses_protect` (BEFORE, row): `DELETING` rejects a course that has enrollments (-20106) with a clear message instead of ORA-02292, `UPDATING` rejects a `max_students` below the number of Active enrollments (-20107).

### 04_audit_cascade_triggers.sql (Phase 3)

- `trg_enrollments_audit` (AFTER, row): writes one audit row for each change, the predicates `INSERTING`, `UPDATING` and `DELETING` set the action.
- `trg_students_status_cascade` (AFTER, row, with WHEN): runs only when a student changes from Active to another status, sets the student's Active enrollments to Dropped and prints how many with `SQL%ROWCOUNT`.
- `trg_enrollments_capacity` (AFTER, statement): one query with GROUP BY and HAVING looks for a course with too many Active enrollments, and the error undoes the whole statement.
- `trg_enrollments_maintenance` (BEFORE, statement): rejects every statement on ENROLLMENTS while the maintenance mode is on.
- The commented experiment for README question 1.

### 05_report_pkg_audit.sql (Phase 4)

`report_pkg` of Assignment 5 is re-created (specification and body) with the new `audit_report(p_since)`:

- explicit outer cursor (OPEN, FETCH, CLOSE) over the distinct audited enrollments since `p_since`, printing the student name and the course code,
- inner cursor with a parameter (`p_enrollment_id`), processed with a cursor FOR loop, printing one line per change in the order it happened,
- the number of inserts, updates and deletes counted with a CASE inside the loop.

### 06_go_live_test.sql (Phase 5.1)

- Uses plain INSERT, UPDATE and DELETE statements, not the `registrar_pkg` procedures.
- Tests G1 to G17 run in **one transaction**, each in its own inner block. A test that expects an error has a `WHEN OTHERS` handler that compares `SQLCODE` with the constant of `trg_support_pkg` and prints PASS, otherwise it prints FAIL with `SQLERRM`.
- The ids that are needed (the G5 enrollment, an existing enrollment for G13 to G16, the new student id) are found with SQL.
- `report_pkg.audit_report` is called before the end, then `ROLLBACK`, then G18 proves with SQL that ENROLLMENTS, STUDENTS, the seats of course 115 and the audit table are back to their original state.

### 07_trigger_management.sql (Phase 5.2)

- Lists all the triggers from USER_TRIGGERS with table, type, event and status.
- Disables `trg_enrollments_audit`, runs `UPDATE enrollments SET score = score WHERE enrollment_id = 1`, shows with SQL that no audit row was written, rolls back and enables the trigger again.
- Shows that every trigger and `trg_support_pkg` are VALID and ENABLED.
- Runs the three Phase 0 baseline queries again.

## How the Triggers Work Together

Order in which the triggers fire for an `INSERT` on ENROLLMENTS:

| Step | Trigger | Timing / level | What it does |
|---|---|---|---|
| 1 | trg_enrollments_maintenance | BEFORE statement | Stops the statement if the maintenance mode is on (R10) |
| 2 | trg_enrollments_before_insert | BEFORE row | Date and status, student Active, GPA for 500-level (R2, R3, R11) |
| 3 | trg_enrollments_score | BEFORE row | Score range, rounding and grade (R5, R6). It uses `FOLLOWS`, so it always runs after step 2 |
| - | Row is inserted | | The foreign keys reject an unknown student or course here |
| 4 | trg_enrollments_audit | AFTER row | Writes the audit row (R7) |
| 5 | trg_enrollments_capacity | AFTER statement | Checks that no course is over capacity (R4) |

If any trigger raises an error, the whole statement is undone, including the audit row of step 4.

The triggers also work as a chain. When a student stops being Active, `trg_students_validate` (BEFORE, row) checks the new status, then `trg_students_status_cascade` (AFTER, row) updates the enrollments, and these updates fire the maintenance, audit and capacity triggers of ENROLLMENTS. This is why the audit table also shows the Dropped enrollments.

All the errors go through `trg_support_pkg.raise_error`, and the triggers use `reg_util_pkg` of Assignment 5 for the grade and the rounding, so there is only one place for each rule.

## Package and Object Dependencies

```
reg_constants_pkg      reg_util_pkg      trg_support_pkg      (packages)
        ^                    ^                  ^
        |                    |                  |
        +----------+---------+------------------+
                   |
        the 8 triggers (bodies use the three packages)

reg_util_pkg  <---  report_pkg.audit_report  ---> ENROLLMENT_AUDIT (table)
```

`trg_support_pkg` does not use the other packages. The triggers become INVALID if one of the packages they use is changed in its specification, and Oracle recompiles them at the next use.

## Public and Private Elements of trg_support_pkg

| Element | Public / Private | Why |
|---|---|---|
| `c_err_...` constants | Public | The triggers, the tests and the lecturer's Go-Live test compare SQLCODE with them. |
| `raise_error` | Public | The only way the triggers raise an error, so all messages have the same format. |
| `set_maintenance_mode`, `is_maintenance_mode` | Public | The Registrar and the triggers need to switch and to read the mode. |
| `error_text` | Private | Only `raise_error` needs the standard texts. |
| `g_maintenance` | Private | If it were public, any program could change the mode without the procedure. |

## Design Decisions

1. **One place for each rule.** The grade and the rounding come from `reg_util_pkg`, the error texts and the maintenance mode from `trg_support_pkg`, the fixed values from `reg_constants_pkg`. No error number such as -20103 is typed inside a trigger.
2. **No COMMIT or ROLLBACK** in any trigger or in any procedure that a trigger calls. The Go-Live test and the person who runs the statement decide.
3. **No mutating-table error.** A row-level trigger never reads or changes its own table. `trg_enrollments_before_insert` reads STUDENTS and COURSES, `trg_courses_protect` reads ENROLLMENTS, and the rule that needs several rows of ENROLLMENTS (R4) is in a statement-level trigger.
4. **The WHEN clause** of `trg_students_status_cascade` keeps the body from running for any other student update. A WHEN clause is plain SQL and cannot read a package constant, so `'Active'` is typed there and explained in a comment.
5. **Maintenance mode is statement-level.** The rule is about the statement, it must fire once before anything is touched, and also when the statement matches no row.
6. **Fixed firing order.** `trg_enrollments_score` uses `FOLLOWS`, so the order of the two BEFORE row triggers does not depend on Oracle.
7. **Audit columns copy the ENROLLMENTS types**, so the audit table stays correct if the columns of ENROLLMENTS are different in another lab database.

## Baseline Results (Phase 0)

Rows returned by the three queries of `01_setup_and_baseline.sql` (before the triggers) and of `07_trigger_management.sql` (after the Go-Live test):

| Query | Rows before the triggers | Rows at the end |
|---|---|---|
| Grade mismatches | ___ | ___ |
| Capacity check | ___ | ___ |
| Formatting check | ___ | ___ |

## README Questions

**Question 1 (Phase 3.3): what happens if the capacity check (rule R4) is put inside `trg_enrollments_before_insert`, and why does the statement-level trigger solve it?**

I put a query that counts the enrollments of the course inside a BEFORE INSERT row-level trigger and tested it with an `INSERT ... SELECT` that inserts several rows (the experiment at the end of `04_audit_cascade_triggers.sql`). The error was **ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it** (screenshot in the PDF). It means that Oracle does not allow a row-level trigger to read or change the table that the statement is changing at that moment, because the table is in the middle of the change and the result would depend on which rows were already inserted. The statement-level trigger `trg_enrollments_capacity` runs once after the whole statement has finished, when ENROLLMENTS is no longer mutating, so it can read all the rows and count the Active enrollments of each course with one GROUP BY and HAVING query. If a course is over capacity, the error undoes the whole statement.

**Question 2 (Phase 5.1): `ALTER TRIGGER` is a DDL statement. What does that mean for the uncommitted changes of my session, and why is trigger management kept out of the Go-Live test?**

In Oracle a DDL statement commits the current transaction before it runs and again after it. So an `ALTER TRIGGER ... DISABLE` in the middle of the Go-Live test would commit all the uncommitted test changes (the new student, the new enrollment, the suspended student, the updated scores and the audit rows), and the final ROLLBACK could no longer undo them. The test would leave permanent changes in the database and G18 would fail. This is why the trigger management is a separate script (`07_trigger_management.sql`): there, nothing is pending when `ALTER TRIGGER` is run, the test change is rolled back **before** the trigger is enabled again.

**Question 3 (Phase 5.2): now that the triggers enforce R3, R4 and R11, which checks inside `registrar_pkg` of Assignment 5 have become redundant? Would I remove them or keep them?**

The checks of `can_enroll` for STUDENT NOT ACTIVE (R3), COURSE FULL (R4) and GPA TOO LOW (R11) now exist twice: in the package and in the triggers. I would **keep them**. The triggers are the last protection and work for everybody, but they answer with an exception and undo the statement. The package checks run before the INSERT and give the Registrar a clear message through the OUT parameter (`Rejected: COURSE FULL`), count the rejected enrollment in the session summary and write it to REGISTRAR_LOG (R8 of Assignment 5). If I removed them, a rejected enrollment would raise an exception, nothing would be counted or logged, and the procedure would have to catch the SQLCODE. The checks for STUDENT NOT FOUND, COURSE NOT FOUND and ALREADY ENROLLED have no trigger at all, so they must stay anyway. The price of keeping both is that a rule is written in two places, which I reduce by using the same constants (`reg_constants_pkg`) in both.

## Lessons Learned

- A trigger protects the data whoever changes it and however it is changed, but it can only stop a statement with an error, so the procedures are still useful for friendly messages.
- Row-level triggers see one row and may not read their own table. A rule that needs several rows belongs in a statement-level trigger.
- `:OLD` and `:NEW` are NULL for an INSERT and a DELETE respectively, which makes one audit trigger enough for the three events.
- DDL commits, so trigger management and testing must be kept apart.
- When several triggers have the same timing and level, `FOLLOWS` makes the order sure.
- Putting the error codes, the messages and the maintenance mode in one package keeps the triggers short and the messages identical.

## Challenges Faced

- Finding the right level for each rule so that no row-level trigger reads its own table (ORA-04091).
- Writing the Go-Live test with plain SQL, one inner block per test, and still finding all the ids with SQL.
- Making G17 agree: the update counter (U) is the rows of G1 plus the Dropped enrollment of G7 plus the update of G12.
- Seeing that the trigger `trg_students_status_cascade` fires the ENROLLMENTS triggers, so the audit table also records the Dropped enrollments.
- Testing all the error codes without leaving anything in the database: one transaction and a final ROLLBACK with proof.

## Submission

All the work is in the folder `Assignment6/` of my branch `29700_Nyakare_Shania_assignment6`, pushed with one or more commits per phase. Nothing was pushed to `main`.