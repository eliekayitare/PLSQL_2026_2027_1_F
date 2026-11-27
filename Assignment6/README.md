# Registrar Module: Triggers (INSY 8311, Assignment 6)

Name: Munana Leslie | ID: 29638
Database: Oracle XE 21c, XEPDB1, user `lecturer`

## What this project is

In Assignment 4 and 5 the rules were only protected when people used my procedures and packages. Someone could still open SQL Developer and change ENROLLMENTS or STUDENTS directly. In this project I moved the most important rules into the database itself, as triggers. Now the rules are enforced however the data is changed. The triggers use a new package, `trg_support_pkg`, and my Assignment 5 packages (`reg_constants_pkg`, `reg_util_pkg`, `report_pkg`).

## Files and run order

Run the scripts in order, from 01 to 07. Script 07 is run after the Go-Live test.

| Script | Phase | What it does |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Makes `ENROLLMENT_AUDIT` and its sequence if they are missing. Runs three baseline queries. |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg` (error codes, `raise_error`, maintenance mode) and its test |
| `03_validation_triggers.sql` | 2 | Four BEFORE row triggers that check and clean the data |
| `04_audit_cascade_triggers.sql` | 3 | The audit trigger, the cascade trigger and two statement-level triggers |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` from Assignment 5, with the new `audit_report` |
| `06_go_live_test.sql` | 5 | The Go-Live test G1 to G18. It ends with a ROLLBACK. |
| `07_trigger_management.sql` | 5 | The administrator script: list, disable and enable a trigger, check the status |

## The triggers

| Trigger | Table | Timing / level | Events | Rules |
|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row, with WHEN | UPDATE OF status | R8 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

## How the triggers work together

- **BEFORE row triggers clean and check the data** before it is stored: names and e-mails, the default date and status, the student's status and GPA, the score and the grade.
- **AFTER triggers react to a change that has already happened:** the audit trigger writes the history, and the cascade trigger drops the enrollments of a student who is no longer Active.
- **Statement-level triggers look at the whole statement:** one checks the capacity of the courses after the statement, and one blocks the statement during maintenance.
- **They also fire each other.** When a student is suspended, `trg_students_status_cascade` updates ENROLLMENTS. That update fires the maintenance, audit and capacity triggers, so every dropped enrollment is audited and checked too.
- **Every error goes through `trg_support_pkg.raise_error`.** All messages have the same format, and no trigger types an error number.

### The order for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` (BEFORE statement). It runs once, first. If maintenance mode is on, it stops everything.
2. `trg_enrollments_before_insert` (BEFORE row). It fills the date and status, then checks the student's status and the GPA rule.
3. `trg_enrollments_score` (BEFORE row). It checks and rounds the score and sets the grade. I used `FOLLOWS` so it always runs after step 2.
4. The row is inserted and the constraints (primary key, foreign keys) are checked.
5. `trg_enrollments_audit` (AFTER row). It writes the audit row.
6. `trg_enrollments_capacity` (AFTER statement). It runs once, after the whole statement, and checks the capacity of the courses. If a course is over capacity, the whole statement is undone.

## Baseline results (Phase 0)

| Query | Rows returned |
|---|---|
| Grade mismatches | 13 |
| Capacity check | 0 (an empty result: no course is over capacity) |
| Formatting check | 0 (all e-mails and names were already clean) |

The mismatches are 13 enrollments whose stored grade did not match the score (for example enrollment 16: score 78.5, stored B, correct C). The Go-Live test (G1) shows that the trigger fixes them, and then the ROLLBACK puts them back. So the baseline queries in script 07 show the same 13 rows again: the test does not change the real data.

## Design decisions

- **Constants and errors in one package.** `trg_support_pkg` holds the nine error codes and `raise_error`. The text of each error is in a private function, so no trigger builds its own message. I added the status values `Inactive`, `Suspended`, `Graduated` and `Dropped` there as constants too. For `Active` and for the 500-level GPA rule I reused `reg_constants_pkg` from Assignment 5.
- **Row level or statement level.** A row trigger must not read the table it belongs to (the mutating-table error), so the capacity rule is statement level. The maintenance rule is also statement level, because it is about the whole statement and not about any row.
- **The grade rule uses the predicates.** `UPDATING('GRADE')` without `UPDATING('SCORE')` means someone tries to change the grade on its own, and it is rejected. In all other cases the grade is calculated again from the score.
- **No foreign key on `ENROLLMENT_AUDIT`.** The audit history must stay even after the enrollment is deleted.
- **A missing e-mail is allowed.** The rule only says what a given e-mail must look like.
- **The `WHEN` clause of the cascade trigger writes `'Active'` directly.** A `WHEN` clause cannot use package constants, so this is the one place where I could not use the constant.
- **Maintenance mode is a private package variable.** It is not in a table, so it only exists for the session that switched it on. It is a flag for that session, not for the whole database.
- **Go-Live test.** It only uses plain INSERT, UPDATE and DELETE statements, and each test is in its own block with a `WHEN OTHERS` handler. I print PASS or FAIL for each test, and I find the enrollment created in G5 with SQL.
- **No COMMIT or ROLLBACK inside any trigger or package** used by a trigger.

## Answers to the README questions

**Question 1 (Phase 3): I first put the capacity check (R4) inside `trg_enrollments_before_insert` and tested it with an INSERT ... SELECT. What error did I get, what does it mean, and why does the statement-level trigger solve it?**

I made a temporary row trigger (`trg_try_capacity`) that counted the Active enrollments of the course. I ran an INSERT ... SELECT that adds two enrollments (this is in script 04, and the screenshot is in the PDF). The error was:

`ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`

It means that a row trigger is not allowed to read or change the table that its own statement is changing. In the middle of the statement the table is only partly changed, so the count could be different for each row. Oracle blocks it to protect me from wrong results.

The statement-level trigger solves it because it runs once, after the statement has finished. At that point the table is not mutating any more, so one query (GROUP BY and HAVING) can count the Active enrollments of all courses and compare them with `max_students`. If a course is over capacity, it raises the error and the whole statement is undone. I dropped the temporary trigger right after the test.

**Question 2 (Phase 5): ALTER TRIGGER is a DDL statement. What does that mean for uncommitted changes, and why is trigger management kept out of the Go-Live test script?**

In Oracle a DDL statement commits the transaction before and after it runs. So if I run ALTER TRIGGER in the middle of my work, everything I changed so far in the session is committed and I can no longer roll it back. The Go-Live test must end with a ROLLBACK so the real data stays as it was. One ALTER TRIGGER inside it would save all the test changes permanently and the ROLLBACK at the end would have nothing to undo. This is why I put the disabling and enabling in a separate script (07).

**Question 3 (Phase 5): Now that the triggers enforce R3, R4 and R11, have the checks inside `registrar_pkg` become redundant? Do I remove or keep them?**

I would keep them. The triggers are the safety net, and the package is the friendly front door. The package checks first and gives a clear message through its OUT parameter, writes a rejected enrollment to REGISTRAR_LOG and counts it in the session summary. A trigger only raises an error, and the statement is undone, so nothing is logged. The package check also stops a bad request before any insert is tried. And if a trigger is disabled (for example by the administrator), the package still protects the data.

The cost is that the same rule exists in two places. To keep them together, both use the same constants from `reg_constants_pkg`, so a rule change only needs one new value.

## Lessons I learned

- A trigger runs whatever the way the data is changed, so it protects the rules in a way that a procedure cannot.
- A row-level trigger cannot read its own table. Rules that need other rows belong in a statement-level trigger.
- A DDL statement such as ALTER TRIGGER commits the transaction, so it must not be mixed with a test that ends in ROLLBACK.
- Putting every error code and message in one package keeps all the errors in the same format.

## Challenges I faced

- Finding the right level and timing for each rule, especially the capacity rule, because of the mutating-table error.
- Making the triggers work together. For example, one trigger changes ENROLLMENTS, and that fires three other triggers.
- Writing the Go-Live test so that each test has its own handler and the whole test can be rolled back and run again.
- The `WHEN` clause cannot use package constants, so I had to type `'Active'` there.
