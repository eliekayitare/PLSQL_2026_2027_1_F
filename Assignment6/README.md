# Guarding the registrar data – triggers (Assignment 6)

**Author:** Hirwa Kayihura Kevin | **ID:** 29019
**Course:** INSY 8311 – Database development with PL/SQL

## How to run

The Assignment 5 packages must already be loaded (reg_constants_pkg, reg_util_pkg, report_pkg) because the triggers reuse them. Then run, in order, on the lecturer user in xepdb1:

```
01_setup_and_baseline.sql
02_trg_support_pkg.sql
03_validation_triggers.sql
04_audit_cascade_triggers.sql
05_report_pkg_audit.sql
06_go_live_test.sql
07_trigger_management.sql
```

Turn on output first with `set serveroutput on`.

## How the triggers work together

| Trigger                       | Table       | Timing / level   | Rules       |
| ----------------------------- | ----------- | ---------------- | ----------- |
| trg_students_validate         | students    | before row       | r1          |
| trg_enrollments_before_insert | enrollments | before row       | r2, r3, r11 |
| trg_enrollments_score         | enrollments | before row       | r5, r6      |
| trg_courses_protect           | courses     | before row       | r9          |
| trg_enrollments_audit         | enrollments | after row        | r7          |
| trg_students_status_cascade   | students    | after row (when) | r8          |
| trg_enrollments_capacity      | enrollments | after statement  | r4          |
| trg_enrollments_maintenance   | enrollments | before statement | r10         |

The before triggers clean and reject bad data; the after-row trigger records what happened; the statement-level triggers handle rules that must look at other rows of the same table.

## Order the triggers fire for an insert on enrollments

1. `trg_enrollments_maintenance` (before statement) – is the system open?
2. `trg_enrollments_before_insert` (before row) – defaults, student active, GPA check.
3. `trg_enrollments_score` (before row) – score range, round, derive grade.
4. The row is inserted.
5. `trg_enrollments_audit` (after row) – write the audit row.
6. `trg_enrollments_capacity` (after statement) – is any course now over capacity?

The two before-row triggers are independent; Oracle may run them in either order, which is fine because they touch different columns.

## Design decisions

- Every error goes through `trg_support_pkg.raise_error` with a constant, so no error number is ever typed inside a trigger and all messages share one format.
- The capacity rule (r4) lives in a **statement-level** trigger: a row trigger cannot query enrollments while enrollments is changing (ORA-04091, the mutating-table error).
- Maintenance mode is a **statement-level** trigger because it blocks the whole operation regardless of row count.
- The status cascade uses a `when` clause so the body only runs on a real move away from 'Active'.
- The triggers reuse `reg_util_pkg.round_score` / `letter_grade` and the `reg_constants_pkg` values instead of repeating them.

## Phase 0 baseline row counts

Before any trigger existed, the three baseline queries in `01_setup_and_baseline.sql` returned:

- Grade mismatches: 13 rows
- Capacity check: 0 rows (an empty result is valid – no course is over capacity)
- Formatting check: 0 rows

## Question 1 (Phase 3)

**Putting the capacity check (r4) inside the before-insert row trigger and testing with insert ... select.**

If the count query `select count(*) from enrollments ...` is placed in a before-**row** trigger on enrollments, a multi-row `insert ... select` fails with **ORA-04091: table ... is mutating, trigger/function may not see it**. A row trigger is not allowed to query the very table that is being changed, because the table is in an inconsistent, half-changed state. The **statement-level** trigger `trg_enrollments_capacity` solves this: it runs once, after the whole statement has finished, when the table is settled and the count is correct.

## Question 2 (Phase 5)

**Alter trigger is DDL – what does that mean for uncommitted changes, and why is trigger management kept out of the go-live test?**

A DDL statement issues an implicit `commit` before and after it runs. So `alter trigger ... disable/enable` would commit any uncommitted DML in the session. The go-live test depends on ending with a clean `rollback` to restore the data; if an `alter trigger` ran in the middle, the test changes would be committed and the rollback could no longer undo them. That is why trigger management lives in its own script, after the test.

## Question 3 (Phase 5)

**Which Assignment 5 registrar_pkg checks are now redundant, and would you remove them?**

The triggers now enforce, in the database itself: the active-student rule (r3), capacity (r4) and the 500-level GPA rule (r11). So the matching checks inside `registrar_pkg.can_enroll` ('STUDENT NOT ACTIVE', 'COURSE FULL', 'GPA TOO LOW') are duplicated by the triggers. I would **keep** them: they let the module give a clean, friendly message before the insert is attempted, instead of catching an ORA-something error, and they keep `registrar_pkg` useful even if a trigger is ever disabled. The triggers are the safety net for people who bypass the module; the package checks are the first, nicer line of defence. Defence in depth, not one or the other.

## Lessons learned

- Triggers enforce rules no matter how the data is changed, even by plain SQL that bypasses the packages.
- The mutating-table error is real and the fix is to move "look at other rows" logic to a statement-level trigger.
- DDL commits, which is why trigger maintenance and transactional tests must stay in separate scripts.

## Challenges faced

- Getting the audit counts to match (i=1, u=73, d=0): the 73 updates are 71 from g1, 1 from the g7 cascade, and 1 from g12.
- Using `updating('grade')` and `updating('score')` so that changing a grade alone is rejected while changing a score re-derives it.
- Ordering the go-live tests so that g7 suspends 1049 before g8 tries to enroll the now-inactive student.
