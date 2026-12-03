# Assignment 6 (Project): Guarding the Registrar Data - Triggers

| | |
|---|---|
| **Student** | isingizwe hugue christopher |
| **Student ID** | 28541 |
| **Course** | INSY 8311 - Database Development with PL/SQL |
| **Branch** | `28541_isingizwe_hugue_christopher_assignment6` |
| **Database** | XEPDB1, user `LECTURER` |

## 1. What this project does

The Registrar Module (Assignments 4 and 5) only protects the data when people use it. This project moves the important rules into the database itself, with triggers, so that they hold even when someone changes `STUDENTS`, `COURSES` or `ENROLLMENTS` with plain SQL in SQL Developer.

It adds one table (`ENROLLMENT_AUDIT`) with a sequence, one package (`trg_support_pkg`), eight triggers, and a new procedure `report_pkg.audit_report`. It reuses `reg_util_pkg` (`letter_grade`, `round_score`) from Assignment 5. The Go-Live test then attacks the tables with plain SQL and proves that the rules hold.

## 2. Contents of the `Assignment6` folder

| File | Phase | Content |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `ENROLLMENT_AUDIT` table, `ENROLLMENT_AUDIT_SEQ`, the three baseline queries |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg`: error-code constants, `raise_error`, maintenance mode, tests |
| `03_validation_triggers.sql` | 2 | 4 BEFORE row-level triggers and their tests |
| `04_audit_cascade_triggers.sql` | 3 | Audit, cascade, capacity and maintenance triggers, the mutating-table demonstration, tests |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` re-created with `audit_report`, tests |
| `06_go_live_test.sql` | 5 | Go-Live test G1 to G18 in one transaction, ending with ROLLBACK |
| `07_trigger_management.sql` | 5 | DBA script: list, disable/enable, VALID/ENABLED check, baseline queries again |
| `README.md` | | This file |
| `ora-04091.png` | | Screenshot used in README question 1 |
| `28541_isingizwe_hugue_christopher_assignment6.pdf` | | Report with the code of every object, all screenshots and the Go-Live table |

### How to run

Connect as `LECTURER` in `XEPDB1` and run the scripts in the order of their numbers (Run Script, F5). The Assignment 4 and 5 objects must already exist and be VALID: the three tables, `reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg` and `report_pkg`. Run `07` after `06`, in a session with no uncommitted work, because `ALTER TRIGGER` commits (see question 2).

## 3. Phase 0: baseline before any trigger existed

| Query | Rows returned | Meaning |
|---|---|---|
| 1. Grade mismatches | **13** | 13 graded enrollments had a stored grade different from the grade rule R5 gives (e.g. enrollment 2: score 88, stored A, correct B) |
| 2. Capacity check | **0** | No course had more Active enrollments than `max_students` (an empty result is a valid answer) |
| 3. Formatting check | **0** | All e-mails were lower case and all names were in proper case |

Run again in `07_trigger_management.sql`, after the Go-Live test had been rolled back, they returned **13, 0 and 0** again. This is expected: the repair done in G1 (71 rows updated, 0 mismatches left) was undone by the ROLLBACK, so the data is exactly as it was.

## 4. The objects and the rules they enforce

| Object | Table | Timing / level | Events | Rules |
|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row, WHEN clause | UPDATE OF status | R8 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

Every trigger starts with a comment header (purpose, table, timing, level, events, rules, author).

`trg_support_pkg` holds the nine error-code constants (`c_err_invalid_student` -20101 up to `c_err_gpa_too_low` -20109), the procedure `raise_error`, and the maintenance mode (`set_maintenance_mode`, `is_maintenance_mode`). The maintenance flag is a private variable in the package body, initialised to FALSE.

## 5. How the triggers work together

**One way to raise errors.** Every trigger rejects a change through `trg_support_pkg.raise_error` with a constant from the package. No error number is typed inside a trigger, so all messages have the same format, for example `ORA-20103: Course is full: ENG101 has 4 of 3 seats taken`.

**Clean first, record last.** The BEFORE row triggers receive the data first and correct or reject it: `trg_students_validate` trims and formats, `trg_enrollments_before_insert` fills defaults and checks the student and the course, and `trg_enrollments_score` rounds the score and derives the grade. Only after the row has been stored does `trg_enrollments_audit` (AFTER) write the audit row. The audit therefore contains only changes that were accepted, with the final, corrected values (for example the derived grade).

**Row-level for one row, statement-level for the whole table.** Rules that need only the row itself, or another table, are row-level (`trg_enrollments_before_insert` reads `STUDENTS` and `COURSES`; `trg_courses_protect` reads `ENROLLMENTS`). The capacity rule has to count other rows of `ENROLLMENTS`, so it is a statement-level trigger that runs after the statement has finished. The maintenance rule does not depend on any row, so it is a statement-level trigger that runs before anything is done.

**A change can start a chain.** When a student stops being Active, `trg_students_status_cascade` updates that student's Active enrollments to Dropped. Those updates fire the `ENROLLMENTS` triggers like any other update: the maintenance gate, the audit trigger (one `U` row per dropped enrollment) and the capacity check. In G7 the cascade dropped one enrollment and wrote exactly one audit row.

**Shared services.** `trg_support_pkg` supplies the error codes, the message format and the maintenance flag; `reg_util_pkg` supplies `letter_grade` and `round_score`; `report_pkg.audit_report` reads what `trg_enrollments_audit` has written.

## 6. Order in which the triggers fire for an INSERT on ENROLLMENTS

1. **`trg_enrollments_maintenance`** (BEFORE statement). Once per statement. If maintenance mode is ON, the statement stops here, before any row is touched.
2. For each row:
   1. **`trg_enrollments_before_insert`** (BEFORE row). Defaults for date and status (R2); student Active (R3); GPA for 500-level courses (R11). The column defaults of `ENROLLMENTS` have already been applied when this trigger starts (see G5), so it cuts the date to midnight.
   2. **`trg_enrollments_score`** (BEFORE row). Score range, rounding, grade derived from the score (R5, R6). It is declared with `FOLLOWS trg_enrollments_before_insert`, so the order of these two is fixed and does not depend on Oracle.
   3. The row is inserted and the constraints (including the foreign keys) are checked.
   4. **`trg_enrollments_audit`** (AFTER row). Writes the `I` row into `ENROLLMENT_AUDIT`.
3. **`trg_enrollments_capacity`** (AFTER statement). Once, after all rows are in. If any course has more Active enrollments than `max_students`, the whole statement is undone.

Other statements on `ENROLLMENTS` use a subset of these:

| Statement | Triggers that fire, in order |
|---|---|
| UPDATE of `score` | maintenance, `trg_enrollments_score`, audit |
| UPDATE of `status` | maintenance, audit, capacity |
| DELETE | maintenance, audit |

## 7. Design decisions

- **Mutating-table rule respected.** No row-level trigger reads the table it is defined on. The only same-table check (capacity) is statement-level.
- **The grade is never trusted.** `trg_enrollments_score` always sets `:NEW.grade` from the score. A change of the grade alone is rejected with `UPDATING('GRADE') AND NOT UPDATING('SCORE')`. `SET score = score` counts as updating the score, which is why it works as the repair statement in G1.
- **Nothing hard-coded that can be derived.** 500-level courses are recognised from the course code with `REGEXP_LIKE`, the GPA limit is a named constant, the status values come from the rule, and the Go-Live test finds its IDs with SQL.
- **Column defaults are taken into account (R2).** `ENROLLMENTS` has `DEFAULT SYSDATE` on `enrollment_date` and `DEFAULT 'Active'` on `status`, and Oracle applies column defaults before a BEFORE INSERT trigger runs. The trigger therefore does not wait for a NULL date; it always sets `:NEW.enrollment_date := TRUNC(NVL(:NEW.enrollment_date, SYSDATE))`, so a new enrollment always gets a date without a time of day.
- **Unknown students and courses are left to the foreign keys.** `trg_enrollments_before_insert` simply returns when the lookup finds nothing.
- **No COMMIT or ROLLBACK in any trigger or in any procedure a trigger calls.**
- **The audit table uses defaults** for `changed_by` (`USER`) and `changed_at` (`SYSTIMESTAMP`), so the trigger cannot forget them; the grade columns are `VARCHAR2(2)` like in `ENROLLMENTS`.
- **The audit report takes the student and course from the audit row**, not from `ENROLLMENTS`, so deleted enrollments are still reported correctly.
- **`report_pkg` was re-created, not replaced.** The four Assignment 5 subprograms are unchanged; only `audit_report` was added.
- **Tests clean up after themselves.** Every test ends with a ROLLBACK, and the Go-Live test proves the original state with a fingerprint (row counts and a hash of the content of the three tables).

**Known limitations.** The maintenance flag is a package variable, so it exists per session: it blocks the session that switched it on, not every user. The capacity check, like any check that only sees committed data and the session's own changes, cannot by itself stop two sessions from filling the last seat at the same moment without extra locking.

## 8. Test results

Screenshots of every test output are in the report. The Go-Live test (`06_go_live_test.sql`) gave **18 of 18 tests passed** in its final run. G5 failed in the first run; the cause and the fix are explained below the table.

| Test | What it checks | Result |
|---|---|---|
| G1 | Repair of old data: 71 rows updated, mismatches 13 to 0 | PASS |
| G2 | New student stored as Jane / Doe / jane.doe@email.com / Active | PASS |
| G3, G4 | Invalid e-mail and invalid status rejected (-20101) | PASS |
| G5 | New enrollment gets today's date and status Active | PASS (FAIL in the first run, see below) |
| G6 | GPA too low for a 500-level course (-20109) | PASS |
| G7 | Cascade: 1 enrollment set to Dropped | PASS |
| G8 | Student not Active (-20102) | PASS |
| G9 | Capacity equal to the Active enrollments allowed | PASS |
| G10 | Course full (-20103), insert undone | PASS |
| G11 | Capacity too low (-20107) | PASS |
| G12 | Score 87.3 stored as 87.5, grade B | PASS |
| G13, G14 | Score 105 rejected (-20104); grade-only change rejected (-20105) | PASS |
| G15 | Delete of a course with enrollments rejected (-20106) | PASS |
| G16 | Maintenance mode blocks a DELETE (-20108) | PASS |
| G17 | Audit rows of the run: I = 1, U = 73, D = 0 | PASS |
| G18 | After ROLLBACK: 75 enrollments, 50 students, course 115 back to 35 seats, 0 audit rows, fingerprint identical | PASS |

**About G5.** In my first run G5 reported FAIL. The enrollment had been inserted with status Active and with today's date, but the stored date was not equal to midnight of today, so it contained a time of day. A query on `USER_TAB_COLUMNS` showed the cause: `ENROLLMENT_DATE` has a column default of `SYSDATE` (and `STATUS` a default of `'Active'`). Oracle applies column defaults before a BEFORE INSERT row trigger runs, so the date was already filled when `trg_enrollments_before_insert` started, and my first version, which only filled the date when it was NULL, never acted. I changed the trigger to always cut the date to midnight (`TRUNC(NVL(:NEW.enrollment_date, SYSDATE))`), compiled it again and ran the whole test again: **18 of 18 passed** (G5: enrollment 76 inserted with date 2026-11-30 and status Active). The screenshots of the other phases were taken before this one-line change; the behaviour they show is unchanged.

Other results: the audit report of the Go-Live run ended with `Inserts: 1 | Updates: 73 | Deletes: 0` (71 from G1, 1 from the cascade, 1 from G12). In `07_trigger_management.sql`, with `trg_enrollments_audit` disabled the `UPDATE` wrote no audit row (0 before, 0 after); after enabling it again the same update wrote one (0 before, 1 after). All 8 triggers are ENABLED and VALID, all packages are VALID, and no invalid object is left in the schema. The ORA-06512 and ORA-04088 lines shown under some results are the error stack that Oracle adds to `SQLERRM`; the application error is the first line.

## 9. The three README questions

### Question 1: why does the capacity check not work in a row-level trigger?

I first tried the capacity check of rule R4 as a row-level BEFORE INSERT trigger on `ENROLLMENTS`. It counted the Active enrollments of the course in `ENROLLMENTS` and compared the count with `max_students`. To keep my real `trg_enrollments_before_insert` intact, I tested it in a temporary trigger with the same logic (`trg_demo_capacity_row`), which I dropped afterwards. I tested it with an `INSERT ... SELECT` of several rows into course 115:

```
SQLCODE = -4091
SQLERRM  = ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
ORA-06512: at "LECTURER.TRG_DEMO_CAPACITY_ROW", line 5
ORA-04088: error during execution of trigger 'LECTURER.TRG_DEMO_CAPACITY_ROW'
```

![ORA-04091 error](ora-04091.png)

**What it means.** While an `INSERT` is running, `ENROLLMENTS` is being changed: some rows of the statement are already in, others are not. A row-level trigger fires in the middle of that, so a query on the same table would see a half-finished state that depends on the order in which the rows happen to be processed. Oracle refuses to give such an unreliable answer and raises ORA-04091 ("table is mutating").

**Why the statement-level trigger solves it.** `trg_enrollments_capacity` is an AFTER STATEMENT trigger. It fires once, when all rows of the statement are stored, and the table is no longer mutating, so it may query it. One query with `GROUP BY` and `HAVING` then checks every course with the complete final state, including all rows of a multi-row `INSERT ... SELECT`. If any course is over capacity, the trigger raises error -20103 and Oracle undoes the whole statement. In test G in `04_audit_cascade_triggers.sql`, both the single-row insert and the `INSERT ... SELECT` were rejected ("ENG101 has 4 of 3 seats taken" and "5 of 3"), and the course still had 3 Active enrollments afterwards.

### Question 2: `ALTER TRIGGER` is DDL. What does that mean for uncommitted changes, and why is trigger management kept out of the Go-Live script?

Oracle issues an implicit COMMIT before and after every DDL statement. So an `ALTER TRIGGER ... DISABLE` or `ENABLE` permanently commits everything that is still uncommitted in the session; those changes can no longer be rolled back.

The Go-Live test depends on the opposite: all 18 tests run as one transaction, and the final ROLLBACK (with the proof in G18) is what puts the data back to its original state. If an `ALTER TRIGGER` were inside that script, the changes made until that point (the repaired grades, the new student, the new enrollment, the audit rows) would be committed and the ROLLBACK would not remove them, so the tables would be changed for good. Disabling a trigger in the middle would also remove the rules the test is supposed to prove. That is why trigger management is a separate script, `07_trigger_management.sql`, run afterwards in a clean session.

The same effect decides the order of the statements inside script 07: the test `UPDATE` is rolled back first, and only then is the trigger enabled again. If I enabled the trigger first, the commit that comes with the DDL would also commit the test update.

### Question 3: which checks in `registrar_pkg` became redundant, and would I remove them?

The checks for rules R3 (the student must be Active), R4 (a seat must be free) and R11 (GPA of at least 3.0 for a 500-level course) in the enrollment logic of `registrar_pkg` now duplicate the triggers. With the triggers in place, an enrollment that breaks one of these rules cannot be stored, whatever code inserts it.

**I would keep them**, as a first line of defence, for these reasons:

1. **They fail early and with context.** The package can stop before the `INSERT`, avoid the work of a statement that will be undone, and handle the problem in its own way (for instance return a clear message) instead of only receiving an exception from inside a trigger.
2. **Triggers can be switched off.** Script 07 shows that a DBA can disable a trigger with `ALTER TRIGGER` (for example during a data load). The module should not become unsafe in that window.
3. **Layers protect each other.** The triggers have the last word, because a package check can pass and the statement can still be rejected at the end of the statement (capacity). The package check is a convenience; the trigger is the guarantee.

The price of keeping them is that the same rule now lives in two places and could drift apart. To limit this, the package checks should use the same sources as the triggers (`reg_constants_pkg` for limits, `reg_util_pkg.seats_left`, and the codes and messages of `trg_support_pkg`), so that a rule changed in one place shows up in both and the user sees the same message either way. I would remove a package check only if it only repeats a trigger without adding anything, and I would not remove anything the triggers do not cover, such as the tuition and report logic.

## 10. Lessons learned

- **BEFORE or AFTER depends on what the trigger does.** Changing or rejecting a value belongs in BEFORE (`:NEW` can still be modified). Recording what really happened belongs in AFTER, so the audit holds only accepted changes with their final values.
- **The mutating-table error is a design signal, not just an error.** It showed me that a rule about other rows of the same table needs another trigger level, and I only understood it properly after seeing ORA-04091 on a multi-row `INSERT ... SELECT`.
- **A rejected statement is undone alone.** When a trigger raises an error, only that statement is rolled back; earlier changes in the transaction stay. This is what lets the Go-Live test run all its failing statements in one transaction (G10 shows the insert undone while the earlier changes survive).
- **`UPDATING('SCORE')` is about the `SET` clause, not about the value.** `SET score = score` re-fires the trigger and so repairs old grades without changing a score.
- **DDL ends the transaction.** This decided how the test and the management scripts had to be separated.
- **Column defaults run before BEFORE INSERT triggers.** G5 failed because `ENROLLMENT_DATE` already had a `SYSDATE` default when my trigger ran, so `IF :NEW.enrollment_date IS NULL` never fired. Testing with a strict check found it, and I fixed the trigger, not the test.
- **Small shared pieces keep triggers short.** Putting messages and the maintenance flag in `trg_support_pkg` and the grade logic in `reg_util_pkg` kept every trigger to a few readable lines.

## 11. Challenges

- **Finding out which trigger fires when.** With several triggers on `ENROLLMENTS` and a cascade from `STUDENTS`, I had to work out the firing order and use `FOLLOWS` so that `trg_enrollments_score` always runs after `trg_enrollments_before_insert`.
- **Avoiding ORA-04091.** The capacity rule could not be a row-level trigger, and the cascade and the course checks had to be placed so that no row-level trigger reads its own table.
- **Old data that did not follow the rules.** The baseline found 13 wrong grades. I used the score trigger itself to repair them (G1) and proved the result with the same query.
- **Writing a Go-Live test without typing IDs.** The IDs created during the test (the G5 enrollment, the new student) are found with SQL, and the test must prove the original state at the end, which led to the fingerprint check in G18.
- **Keeping the test in one transaction.** No DDL and no COMMIT could appear in it, which is why trigger management had to be a separate script.
- **A failure I did not expect (G5).** The trigger looked correct and the printed values looked right (right day, status Active), so I had to reason from the failed comparison to the time of day, and then confirm the column default with a query before changing the trigger.
- **Reading the output.** `SQLERRM` includes the ORA-06512 and ORA-04088 stack lines, so I had to make clear in the report which line is the application error.

