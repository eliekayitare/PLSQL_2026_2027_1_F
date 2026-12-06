# Assignment 6: Guarding the Registrar Data 

Umunyehirwe Jehovah Jireh Amina
20251SEN247
INSY 8311 Database Development with PL/SQL

## What is in this folder

| File | Phase | What it does |
|------|-------|--------------|
| `01_setup_and_baseline.sql` | 0 | Creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ`, then runs the three baseline queries |
| `02_trg_support_pkg.sql` | 1 | The package with the error codes, `raise_error` and maintenance mode, with its test |
| `03_row_level_triggers.sql` | 2 | The four BEFORE row-level triggers with their tests (G1 to G6, G8, G9, G11 to G15) |
| `04_audit_cascade_statement_triggers.sql` | 3 | The audit, cascade, capacity and maintenance triggers with their tests |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` again, with the new `audit_report` and a test |
| `06_go_live_test.sql` | 5.1 | The Go-Live test G1 to G18, one transaction that ends with ROLLBACK |
| `07_trigger_management.sql` | 5.2 | The script for the database administrator |
| `20251SEN247_Umunyehirwe_Jehovah_Jireh_Amina_assignment6.pdf` | | Report with the code, the screenshots and the test table |

## How to run

Run the files in order, from 01 to 07, with F5 in SQL Developer. The Assignment 5 packages (`reg_constants_pkg`, `reg_util_pkg`, `report_pkg`) must already exist.

- `01` can be run again, it creates the audit table and the sequence only when they are missing.
- `02` to `05` use `create or replace`, so they can be run again.
- `06` ends with ROLLBACK, so it can be run again with the same results.
- `07` leaves every trigger enabled and the data unchanged, so it can be run again too.

Every test block in `03`, `04` and `05` also ends with a ROLLBACK, so the data stays at 50 students, 15 courses and 75 enrollments.

## Phase 0: rows returned by the baseline queries

| Query | Rows returned |
|-------|---------------|
| 0.2(a) Grade mismatches | 13 |
| 0.2(b) Capacity check | 0 (no course has more Active enrollments than seats, an empty result is a valid answer) |
| 0.2(c) Formatting check | 0 (every e-mail is in lower case and every name is in proper case) |

The same three queries were run again at the end in `07_trigger_management.sql` and gave the same numbers, because the Go-Live test rolled everything back. The 13 grade mismatches are only repaired inside the Go-Live test (G1), and the repair was undone by the ROLLBACK.

## The triggers

| Trigger | Table | Timing and level | Events | Rules |
|---------|-------|------------------|--------|-------|
| `trg_students_validate` | `STUDENTS` | BEFORE, row | INSERT OR UPDATE | R1 |
| `trg_enrollments_before_insert` | `ENROLLMENTS` | BEFORE, row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | `ENROLLMENTS` | BEFORE, row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_courses_protect` | `COURSES` | BEFORE, row | DELETE OR UPDATE OF max_students | R9 |
| `trg_enrollments_audit` | `ENROLLMENTS` | AFTER, row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_students_status_cascade` | `STUDENTS` | AFTER, row, with WHEN | UPDATE OF status | R8 |
| `trg_enrollments_capacity` | `ENROLLMENTS` | AFTER, statement | INSERT OR UPDATE OF status | R4 |
| `trg_enrollments_maintenance` | `ENROLLMENTS` | BEFORE, statement | INSERT OR UPDATE OR DELETE | R10 |

All the triggers are short. They reuse `reg_util_pkg.letter_grade` and `reg_util_pkg.round_score`, the constants of `reg_constants_pkg`, and `trg_support_pkg` for the error messages and for maintenance mode. The maintenance flag is a private variable in the body of `trg_support_pkg`, so it can only be changed with `set_maintenance_mode`.

## Go-Live test result

All 18 tests passed (G1 to G18), and there is no difference between the expected and the actual results.

- G1 updated 71 rows, and the grade mismatches went from 13 to 0.
- G17 gave I = 1, U = 73, D = 0. The 73 updates are the 71 rows of G1, the 1 cascade update of G7 and the 1 score update of G12. The delete of G16 was refused, so it wrote no audit row. The insert of G10 was refused and undone together with its audit row.
- The audit report showed 72 enrollments, which is the 71 graded enrollments plus the new enrollment of G5. The 3 ungraded enrollments were not touched by G1, so they have no audit rows.
- After the ROLLBACK (G18) the database had 75 enrollments, 50 students, 35 seats in course 115 and no audit rows, the same as before the test.

## Answers to the README questions

**Question 1: the capacity check inside `trg_enrollments_before_insert`**

I first put the capacity check of rule R4 inside the row-level trigger `trg_enrollments_before_insert`. The trigger counted the Active enrollments of the course and compared the count with `max_students`. Then I ran an `INSERT ... SELECT` that inserts two rows, and Oracle gave this error (screenshot `P3_3_mutating_error`):

```
ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
```

What it means: a row-level trigger runs once for every row, while the statement is still in the middle of changing the table. At that moment the table is half changed, so a query on it would give different answers depending on how many rows were already inserted. Oracle does not allow it and raises ORA-04091 when a row-level trigger reads the table that the same statement is changing. (A single-row `INSERT ... VALUES` does not show the problem, only a statement that changes several rows does.)

Why the statement-level trigger solves it: `trg_enrollments_capacity` runs only once, after the whole `INSERT` or `UPDATE` statement is finished. At that point the table is no longer mutating, so it can run one `GROUP BY` and `HAVING` query on the final state and look for any course with more Active enrollments than seats. If it finds one, it raises -20103 and Oracle undoes the whole statement. The same two-row `INSERT ... SELECT` then worked (test in `04_audit_cascade_statement_triggers.sql`), and a single insert into a full course was refused (G10).

**Question 2: `ALTER TRIGGER` is DDL**

DDL statements (`CREATE`, `ALTER`, `DROP`) commit the current transaction in Oracle, before and after they run. So an `ALTER TRIGGER` in the middle of a session commits every uncommitted change made until then, and those changes can no longer be rolled back.

That is why trigger management is kept out of the Go-Live test script. The Go-Live test is one transaction that must end with a ROLLBACK to prove that the data is back to its original state. If `ALTER TRIGGER` was inside it, all the test changes would be committed at that point and the final ROLLBACK would restore nothing. In `07_trigger_management.sql` the `alter trigger ... disable` comes first, before any change of data, so nothing is committed by accident. Then the update and the ROLLBACK follow, and the trigger is enabled again.

**Question 3: the checks of `registrar_pkg` that became redundant**

Three checks of the private function `can_enroll` in `registrar_pkg` are now also enforced by triggers: `STUDENT NOT ACTIVE` (R3, `trg_enrollments_before_insert`), `COURSE FULL` (R4, `trg_enrollments_capacity`) and `GPA TOO LOW` (R11, `trg_enrollments_before_insert`). The other checks (`STUDENT NOT FOUND`, `COURSE NOT FOUND`, `ALREADY ENROLLED`) are not covered by the triggers, they are covered only by the foreign keys and the unique constraint, so they stay in any case.

I would keep the three checks, for these reasons:

- The package reports problems with a message and a row in `REGISTRAR_LOG` (`ENROLL_REJECTED` with the reason), as the module was built. If the check was removed, the insert would raise an exception (ORA-20102, ORA-20103 or ORA-20109) and the procedure would have to catch it to keep the same message and the same log row.
- The check stops the bad enrollment before the insert, so no row is inserted and undone.
- The triggers are the last guard for anything that bypasses the module, and the package check is the polite first guard for the people who use the module. Two layers do no harm.

The price is that the same rule is written in two places, so if a rule changes, both places must change. The constants in `reg_constants_pkg` help, because the numbers (3.0, 500) are written only once.

## What I learned

- A trigger runs by itself on every change of the table, so the rules hold even when someone bypasses the procedures with plain SQL. The Go-Live test proves it, because it uses only `INSERT`, `UPDATE` and `DELETE`.
- BEFORE triggers change `:NEW` before the row is stored (cleaning, rounding, the grade). AFTER triggers are for what must happen once the row is final (the audit and the cascade).
- A row-level trigger cannot read its own table (ORA-04091). A statement-level trigger can, after the statement is finished.
- `RAISE_APPLICATION_ERROR` inside a trigger undoes the statement that fired it, and one package (`trg_support_pkg`) gives every error a code and a standard text.
- DDL commits, so `ALTER TRIGGER` must never be in the middle of a transaction I want to roll back.

## Challenges

- The `WHEN` clause of `trg_students_status_cascade` cannot use package constants, so it uses the text `'Active'` directly.
- The first `INSERT ... SELECT` of the capacity test failed with `ORA-00001` (unique constraint), because two of the students I chose were already enrolled in the course. I changed it to let SQL pick two Active students who are not enrolled yet.
- The grade rule (R6) had to allow the trigger itself to change the grade when the score changes, so the check only refuses a grade that changes while the score does not.
- Sequence numbers are not rolled back. After a ROLLBACK the next `audit_id` and `enrollment_id` are higher than before, which is normal.

## Notes

- The score is rounded to the nearest 0.5 by `reg_util_pkg.round_score` (87.3 becomes 87.5) and the grade always comes from the score with `reg_util_pkg.letter_grade`.
- Rule R11 uses the first digits of the course code (CS501 has 501, so it is a 500-level course), with the level and the minimum GPA taken from `reg_constants_pkg`.
- `05_report_pkg_audit.sql` creates `report_pkg` again with the four routines of Assignment 5 unchanged and `audit_report` added.
- `FN_SQUARE` and the other functions and procedures from earlier exercises are still in the schema and are not part of this module.
