# INSY 8311 – Database Development with PL/SQL

**Name: Manirarora Izabayo Remy
**ID:** 28949

**Course:** INSY 8311 – Database Development with PL/SQL


## Assignment 6: Guarding the Registrar Data – Triggers

## 1. Project overview

In Assignments 4 and 5, I worked on the Registrar Module using procedures, functions and packages. The problem was that a person could still change student or enrollment information directly using SQL Developer without calling those procedures. In this assignment, I used database triggers to check the rules automatically whenever someone inserts, updates or deletes records. I also added an audit table so that enrollment changes can be followed later.

## 2. Project files

- **01_setup_and_baseline.sql:** Creates `enrollment_audit` and its sequence, and checks the original data.
- **02_trg_support_pkg.sql:** Creates shared error messages, error codes and a session maintenance-mode setting.
- **03_validation_triggers.sql:** Creates the four BEFORE row triggers for students, enrollments, scores and courses.
- **04_audit_cascade_triggers.sql:** Creates the audit, student-status cascade, capacity and maintenance triggers.
- **05_report_pkg_audit.sql:** Adds `audit_report` to `report_pkg` without removing the Assignment 5 routines.
- **06_go_live_test.sql:** Runs G1–G18 and rolls back the temporary test changes.
- **07_trigger_management.sql:** Disables and re-enables the audit trigger and checks the final database status.

## 3. How to run the project

1. Open Oracle SQL Developer and connect to the lecturer schema in XEPDB1, using the prepared lab database and the required Assignment 5 packages.
2. Open each numbered `.sql` file and run it with **F5**, starting with `01` and ending with `07`.
3. Check the Script Output after each file. Package bodies and triggers should compile without errors.
4. Run the Go-Live test as a script. It uses a final `rollback` to undo its test data.
5. Run trigger management last. Check that all eight triggers are `ENABLED` and `VALID`.

**Important:** Do not commit the temporary Go-Live changes. The trigger management file uses `alter trigger`, which makes an implicit commit in Oracle, so its test update is rolled back before the audit trigger is enabled again.

## 4. Baseline results

Before adding the triggers, I checked the existing data using SQL queries:

| Baseline check | Rows returned |
|---|---:|
| Grades that did not match their scores | 13 |
| Courses over their allowed capacity | 0 |
| Students with incorrectly formatted names or emails | 0 |

This showed that the main existing data problem was the stored letter grades. The Go-Live test corrected the grades temporarily and confirmed zero mismatches. Its final rollback restored the original database, so the baseline data was not permanently changed.

## 5. Triggers and the rules they enforce

| Trigger | Timing and level | Purpose | Rules |
|---|---|---|---|
| `trg_students_validate` | BEFORE INSERT/UPDATE, ROW | Formats names and emails; checks student status and email | R1 |
| `trg_enrollments_before_insert` | BEFORE INSERT, ROW | Sets enrollment defaults; checks active student and 500-level GPA | R2, R3, R11 |
| `trg_enrollments_score` | BEFORE INSERT/UPDATE, ROW | Checks and rounds scores; calculates grades; rejects grade-only changes | R5, R6 |
| `trg_courses_protect` | BEFORE UPDATE/DELETE, ROW | Prevents deleting used courses or reducing capacity too far | R9 |
| `trg_enrollments_audit` | AFTER INSERT/UPDATE/DELETE, ROW | Records enrollment changes in the audit table | R7 |
| `trg_students_status_cascade` | AFTER UPDATE, ROW | Drops active enrollments when a student stops being active | R8 |
| `trg_enrollments_capacity` | AFTER INSERT/UPDATE, STATEMENT | Checks that active enrollment counts stay within capacity | R4 |
| `trg_enrollments_maintenance` | BEFORE INSERT/UPDATE/DELETE, STATEMENT | Blocks enrollment changes while maintenance mode is on | R10 |

The `trg_support_pkg` package keeps the error codes and messages together. I reused `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` from Assignment 5 instead of writing the same calculations again.

## 6. How the triggers work together and their firing order

For an `INSERT` into `ENROLLMENTS`, the triggers work in these stages:

1. **BEFORE STATEMENT:** `trg_enrollments_maintenance` checks maintenance mode. If it is on, the insert is rejected.
2. **BEFORE EACH ROW:** `trg_enrollments_before_insert` supplies missing defaults and checks the student's status and GPA. `trg_enrollments_score` checks the score and calculates the grade. These are both BEFORE ROW triggers; their order relative to each other is not guaranteed unless explicitly specified with a firing-order clause.
3. **AFTER EACH ROW:** `trg_enrollments_audit` writes the insert details to `enrollment_audit`.
4. **AFTER STATEMENT:** `trg_enrollments_capacity` checks whether any course now has too many active enrollments. If the limit is exceeded, it raises an error and the whole insert statement is undone, including its audit rows.

For an update to a student's status, `trg_students_status_cascade` can update related enrollments to `Dropped`. Those enrollment updates also fire the applicable enrollment triggers, including the audit trigger. This is how the triggers cooperate without requiring staff to call the Registrar procedures manually.

## 7. Design decisions

I used **BEFORE ROW** triggers when I needed to check or change the values of one row using `:new` and `:old`. I used an **AFTER STATEMENT** trigger for course capacity because it needs to count enrollment rows after the statement has finished. This avoids querying the changing `enrollments` table from its own row trigger.

I used a separate `enrollment_audit` table so that the old and new values, the action, the username and the time are saved together. I also used one support package for errors and maintenance mode, which makes the triggers easier to understand and maintain. I did not put `commit` or `rollback` inside triggers because they must remain part of the user's transaction.

For reporting, I extended the existing `report_pkg` with `audit_report(p_since ...)`. The procedure uses an explicit outer cursor with `open`, `fetch` and `close` to find audited enrollments, then a parameterized inner cursor to display each enrollment's history. It also counts inserts, updates and deletes.

## 8. Go-Live test results (G1–G18)

All 18 tests passed in SQL Developer.

| Test | Actual result |
|---|---|
| G1 | Grade mismatches became 0 after the score update |
| G2 | Names and email were formatted; missing status became `Active` |
| G3 | Invalid email rejected (`-20101`) |
| G4 | Invalid student status rejected (`-20101`) |
| G5 | New enrollment received today's date and `Active` status |
| G6 | Low-GPA student rejected from 500-level course (`-20109`) |
| G7 | Suspending student 1049 changed 1 active enrollment to `Dropped` |
| G8 | Suspended student could not enroll (`-20102`) |
| G9 | Course 115 accepted capacity 3 with 3 active enrollments |
| G10 | Another enrollment in the full course was rejected (`-20103`) |
| G11 | Reducing capacity below active enrollment count rejected (`-20107`) |
| G12 | Score 87.3 became 87.5 and grade `B` |
| G13 | Score 105 rejected (`-20104`) |
| G14 | Changing only the grade rejected (`-20105`) |
| G15 | Deleting a course with enrollments rejected (`-20106`) |
| G16 | Maintenance mode blocked an enrollment delete (`-20108`) |
| G17 | Audit totals: **1 insert, 73 updates, 0 deletes** |
| G18 | Rollback restored the original database counts |

The audit report displayed student names, course codes, old and new values, the user (`LECTURER`) and timestamps. It showed **74 audit records** during the tests. After rollback, there were **0 audit records**, as expected.

## 9. Trigger management results

I checked all eight triggers before and after the management test. At first, all were `ENABLED`. I disabled `trg_enrollments_audit`, updated enrollment 1, and checked the audit table. The audit count stayed at **0**, which proved that the disabled trigger did not record the change. I rolled back the update and enabled the audit trigger again.

The final verification showed:

| Check | Final result |
|---|---:|
| Enabled triggers | 8 |
| Valid trigger objects | 8 |
| Enrollments | 75 |
| Students | 50 |
| Course 115 maximum students | 35 |
| Audit records | 0 |

## 10. Answers to the three design questions

### Question 1: Why not check course capacity in a BEFORE ROW trigger on ENROLLMENTS?

A row-level trigger on `enrollments` should not query the same table while Oracle is changing it. That can cause the `ORA-04091` mutating-table error because the rows are not in a stable state yet. I placed the capacity check in an **AFTER STATEMENT** trigger instead. At that point, the statement's row changes can be counted safely, and an error can still cancel the statement if the course is over capacity.

### Question 2: Why must we be careful when disabling or enabling triggers?

Commands such as `alter trigger ... disable` and `alter trigger ... enable` are DDL statements. Oracle performs an implicit commit around successful DDL, so an earlier uncommitted change might be saved unexpectedly. In my management script, I disabled the audit trigger first, made one test update, checked that no audit record appeared, rolled back that update, and only then enabled the trigger again. This kept the original data safe.

### Question 3: Why keep checks in both REGISTRAR_PKG and the triggers?

The `registrar_pkg` procedures are useful because they guide normal Registrar operations and can return clear messages. But someone might bypass the package and run SQL directly. Triggers protect the tables even in that situation. Some checks overlap, such as active-student status, course capacity and the GPA requirement for 500-level courses. I kept the trigger checks because they give an extra level of protection for all changes, while the package still provides the normal interface for users.

## 11. Challenges I faced

One challenge was understanding when to use a row-level trigger and when to use a statement-level trigger. At first, the capacity rule looked like a normal row check, but it actually needs information from other enrollments. I learned why the mutating-table problem matters and why the capacity check belongs after the statement.

Another challenge was making different triggers work together. For example, changing a student's status also updates enrollments, which starts other triggers. I had to think about these related actions carefully. I also needed to preserve my existing `report_pkg` routines when adding the new audit report. Testing each phase separately helped me confirm that everything still compiled and worked.

## 12. What I learned

This assignment helped me understand the difference between BEFORE and AFTER triggers, and between ROW and STATEMENT triggers. I practiced using `:old` and `:new`, raising custom errors, recording an audit trail and controlling triggers with `alter trigger`. I also learned that triggers run inside the same transaction as the SQL statement, so a rollback can undo both the data changes and the audit records. Most importantly, I understood how triggers protect database rules even when someone does not use the application procedures.

## 13. Conclusion

I completed the Registrar trigger project by creating the audit table, support package, eight triggers and an audit report. All G1–G18 Go-Live tests passed, and all eight triggers were enabled and valid at the end. The final rollback checks confirmed that the original lab data was preserved. This project showed me how automatic database rules can make the Registrar Module more reliable and easier to monitor.