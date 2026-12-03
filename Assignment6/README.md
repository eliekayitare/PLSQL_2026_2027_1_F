# Assignment 6: Guarding the Registrar Data – Triggers

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Benjamin Mpano (20251SEN283)
**Branch:** `20251SEN283_benjamin_mpano_assignment6`

## 1. What is in this folder

| File | Phase | Purpose |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` (only if missing) and runs the three baseline queries with a row-count summary |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg`: the 9 error-code constants, `raise_error`, maintenance mode, status and e-mail checks, with its test block |
| `03_validation_triggers.sql` | 2 | The four BEFORE row triggers: `trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect` |
| `04_audit_cascade_triggers.sql` | 3 | `trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, `trg_enrollments_maintenance`, and the ORA-04091 demo for question 1 |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` re-created with the new `audit_report` procedure, with its test |
| `06_go_live_test.sql` | 5 | Go-Live test G1–G18 with plain SQL, one transaction, ending with `ROLLBACK` |
| `07_trigger_management.sql` | 5 | Trigger list, disable/enable of the audit trigger, validity check, baseline queries again |
| `README.md` | | This file |
| `20251SEN283_benjamin_mpano_assignment6.pdf` | | Report: the code of every object, a screenshot of every test output, the completed Go-Live table |

## 2. Environment and how to run

- Oracle Database XE 21c (Docker), pluggable database `XEPDB1`, user `lecturer`, SQL Developer.
- The Assignment 5 packages `reg_constants_pkg`, `reg_util_pkg` and `report_pkg` must exist; they are reused here.
- Run the scripts with F5 in the order of their numbers, `01` to `07`. `01` creates the audit table only when it is missing, and every package and trigger uses `CREATE OR REPLACE`, so the scripts can be run again.
- `06` ends with `ROLLBACK`; no trigger, and no procedure a trigger calls, commits or rolls back.
- `07` must be run after `06`, never inside it (see question 2).

## 3. Baseline (Phase 0)

| Query | Rows returned |
|---|---|
| Grade mismatches (stored grade differs from the R5 grade of the score) | 13 |
| Courses with more Active enrollments than `max_students` | 0 (no course is over capacity, a valid result) |
| Students with an e-mail not in lower case or names not in proper case | 0 |

The same queries in `07` returned 13, 0 and 0 again, because the Go-Live test was rolled back and a trigger corrects a row only when that row is inserted or updated. G1 showed that re-saving the scores corrects all 13 grades.

## 4. How the triggers work together

| Trigger | Table | Timing / level | Events | Rules |
|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row, WHEN | UPDATE OF status | R8 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |

The **BEFORE row** triggers clean and check each row before it is written: they can still change `:NEW`, so they put names, e-mails, dates, statuses, scores and grades into the right form, and they stop bad rows early. The **AFTER row** triggers react to a change that has been made: the audit trigger records it, and the cascade trigger passes a student's new status on to his or her enrollments. The **statement** triggers handle rules about the whole statement: maintenance mode is checked once before anything happens, and the capacity rule is checked once after all rows are in, when ENROLLMENTS may be queried safely.

They share their logic through packages. Every error goes through `trg_support_pkg.raise_error` with one of its constants, so all messages have the same format (`ORA-20103: Course is full: ENG101 has 4 Active enrollments for 3 seats`). Fixed values come from `reg_constants_pkg`, and the score trigger reuses `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` from Assignment 5.

The triggers also fire each other. When a student is suspended (G7), `trg_students_validate` checks the new status, then `trg_students_status_cascade` updates the student's Active enrollments to Dropped. That UPDATE on ENROLLMENTS fires `trg_enrollments_maintenance`, `trg_enrollments_audit` (one U row per dropped enrollment) and `trg_enrollments_capacity`.

### 4.1 Firing order for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` (BEFORE statement): rejects the whole statement if maintenance mode is on.
2. For each row, the BEFORE row triggers `trg_enrollments_before_insert` (date and status defaults, Active student, 500-level GPA) and `trg_enrollments_score` (score range, rounding, grade). Oracle does not guarantee which of these two fires first; they do not depend on each other, so the order does not matter.
3. The row is inserted and the constraints are checked (primary key, unique student and course, foreign keys).
4. `trg_enrollments_audit` (AFTER row): writes the `I` row in ENROLLMENT_AUDIT.
5. `trg_enrollments_capacity` (AFTER statement): after the last row, checks that no course is over capacity; if one is, the error undoes the whole statement, including the audit rows (G10).

## 5. Design decisions

- **Short triggers, logic in packages.** The standard messages and the maintenance flag are in `trg_support_pkg`, together with `is_valid_status` and `is_valid_email`, so `trg_students_validate` only cleans the values and calls them. The maintenance flag is a private package variable, initialised to FALSE, that can only be changed through `set_maintenance_mode`.
- **No typed error numbers or rule values in the triggers.** Errors use the `c_err_*` constants, and limits such as the score range, the 500 level and the minimum GPA come from `reg_constants_pkg`. The only literal is `'Active'` in the `WHEN` clause of the cascade trigger, because a `WHEN` clause is plain SQL and cannot read package constants.
- **500-level check:** the number in the course code is cut to hundreds with `TRUNC(n, -2)` and compared with `reg_constants_pkg.c_advanced_level`.
- **Unknown students and courses** are left to the foreign keys, as the brief asks: if the lookup in `trg_enrollments_before_insert` finds nothing, the trigger returns and the foreign key rejects the row.
- **NULL e-mail:** a missing e-mail is accepted because the column is optional; any e-mail that is given must have the form `x@y.z`.
- **Capacity at statement level:** the check reads ENROLLMENTS, so it cannot be in a row trigger (question 1).
- **Go-Live test without typed IDs or totals:** the new student ID is `MAX(student_id) + 1`, the G5 enrollment ID comes from `RETURNING`, and the counts before the test are kept in bind variables so that G18 compares with them. G17 calculates its own expected number of updates from the rows G1 changed.

## 6. README questions

### Question 1 (Phase 3): the capacity check of R4 in a row trigger

I put the check in a temporary BEFORE INSERT row trigger, `trg_demo_capacity_row`, that counted the Active enrollments of the course in ENROLLMENTS, and inserted with `INSERT INTO enrollments ... SELECT ... FROM dual`. The statement failed with:

```
ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
ORA-06512: at "LECTURER.TRG_DEMO_CAPACITY_ROW", line 5
ORA-04088: error during execution of trigger 'LECTURER.TRG_DEMO_CAPACITY_ROW'
```

The screenshot is in the report (Phase 3). The error means that a row-level trigger tried to read the table that its own statement is changing. While the statement is running, ENROLLMENTS is "mutating": some rows may already be changed and others not, so a count taken inside the row trigger would depend on the order in which Oracle processes the rows. Oracle therefore does not allow it. (A single-row `INSERT ... VALUES` is an exception that Oracle allows, which is why the test uses `INSERT ... SELECT`.)

The statement-level trigger `trg_enrollments_capacity` solves the problem because it fires once, after the whole statement has finished. At that moment the table is no longer mutating, so the trigger may query it, and it sees every row the statement added. If a course is over capacity, the error undoes the whole statement, as G10 shows.

### Question 2 (Phase 5): ALTER TRIGGER is DDL

`ALTER TRIGGER` is a DDL statement, and Oracle runs an implicit `COMMIT` before (and after) every DDL statement. Any uncommitted changes in the session are therefore made permanent at that moment and can no longer be rolled back.

If the trigger management were inside the Go-Live test, the first `ALTER TRIGGER` would commit the test data: the student Jane Doe, the G5 enrollment, the corrected grades of G1, the suspended student and the audit rows. The final `ROLLBACK` would then undo nothing, and G18 would fail. That is why `07_trigger_management.sql` is a separate script that runs after the test. Inside `07` the order also matters: the trigger is disabled first (nothing is pending), then the `UPDATE` is made and checked, then rolled back, and only then is the trigger enabled again, so the test update is never committed.

### Question 3 (Phase 5): checks in registrar_pkg that have become redundant

The private function `can_enroll` in `registrar_pkg` checks three rules that the triggers now enforce:

- **STUDENT NOT ACTIVE** (R3): now also enforced by `trg_enrollments_before_insert` (-20102).
- **COURSE FULL** (R4): now also enforced by `trg_enrollments_capacity` (-20103).
- **GPA TOO LOW** (R11): now also enforced by `trg_enrollments_before_insert` (-20109).

In the same way, the range check and the grade derivation in `record_score` (R5, R6) are repeated by `trg_enrollments_score`.

I would keep them. The triggers are the guarantee: they protect the data even when someone bypasses the module. The package checks are the friendly front door: they return a clear message such as `Rejected: COURSE FULL`, write an `ENROLL_REJECTED` row in `REGISTRAR_LOG` and update the session counters. If they were removed, an enrollment into a full course would only fail with an exception from the trigger. `enroll_student` does not handle that exception, so no rejection would be logged and the counters would be wrong. Keeping the two levels costs a little duplication, but both read the same values from `reg_constants_pkg`, so they cannot drift apart.

## 7. How I tested

I ran the scripts in order and checked each output before going on. The screenshots are in the PDF report.

- **Phase 0:** the table and sequence were created; the baseline gave 13 grade mismatches, 0 courses over capacity and 0 formatting problems.
- **Phase 1:** two inner blocks raised -20103 and -20109, and in both cases `SQLCODE` equalled the constant (PASS). Maintenance mode started OFF. `letter_grade` and `round_score` from Assignment 5 gave B, F, NULL and 87.5, 87, 100.
- **Phase 2 and 3:** all eight triggers compiled and are `ENABLED` and `VALID`. The row-level capacity check gave ORA-04091 with `INSERT ... SELECT` (question 1).
- **Phase 4:** the audit report showed I, U, U, D for one test enrollment in the right order, with 78.3 stored as 78.5 (C). With a future `p_since` it reported nothing, and after the `ROLLBACK` the audit table was empty.
- **Phase 5:** G1 to G16 all printed PASS. G17 counted I = 1, U = 68 and D = 0, the numbers the test expected. After the `ROLLBACK`, G18 showed 70 enrollments and 50 students as before, course 115 back to 35 seats, no audit rows and student 1049 Active. In `07`, disabling the audit trigger meant no audit row was written for an update, and every trigger and the package were `VALID` and `ENABLED` at the end.

**Differences from the brief:** my lab database has 70 enrollments instead of 75, and 66 of them have a score. G1 therefore updated 66 rows instead of 71, G17 counted 68 updates instead of 73 (66 + 1 for G7 + 1 for G12), and G18 shows 70 enrollments instead of 75. The behaviour tested is the same.

## 8. Lessons learned

- BEFORE row triggers are the place to clean and check data, because they can still change `:NEW`. AFTER triggers see the final row and suit auditing and cascades.
- The choice between row and statement level depends on what the rule needs. A rule about one row belongs in a row trigger; a rule about the whole table, such as capacity, or about the statement itself, such as maintenance mode, belongs in a statement trigger.
- A row trigger cannot read its own table (ORA-04091). Seeing the error in the demo made it clear why the capacity rule had to move.
- `INSERTING`, `UPDATING('column')` and `DELETING` let one trigger handle several events, and a `WHEN` clause stops the body from running at all when it is not needed.
- Triggers fire each other, so one `UPDATE` on STUDENTS can change ENROLLMENTS and write audit rows.
- One error procedure with constants gives every rule the same message format and lets a test compare `SQLCODE` with a name instead of a number.
- DDL commits, so trigger management must stay out of a test that ends with `ROLLBACK`.

## 9. Challenges

- **Where to put the capacity rule.** The obvious place, the BEFORE INSERT row trigger, cannot read ENROLLMENTS. I built the demo trigger to see the ORA-04091 error, then moved the check to an AFTER statement trigger.
- **Package constants in the WHEN clause.** A `WHEN` clause is SQL and cannot read `reg_constants_pkg`, so `'Active'` had to be written there; I explained it in the trigger header.
- **Expected numbers that did not match.** With 70 enrollments in my database, G1, G17 and G18 could not give 71, 73 and 75. I made the test count the rows itself and compare with values measured before it started.
- **Times in the audit report.** The times are two hours behind Kigali time because the Oracle container uses UTC.
