# Assignment 6 – Guarding the Registrar Data (Triggers)

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Munezero Sandra | **ID:** 28759
**Branch:** `28759_Sandra_Munezero_assignment6`

---

## 1. What this project does

The Registrar tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`) used to be protected only by the
procedures of Assignments 4 and 5. Anyone who ran a plain `INSERT` or `UPDATE` bypassed every
rule. In this assignment the rules R1–R11 are moved **into the tables themselves** with triggers,
so they apply to every statement, whoever writes it. A shared package, `trg_support_pkg`, holds the
error codes, the standard error format and the maintenance-mode switch

## 2. How to run (in this order, in SQL Developer or SQL\*Plus)

| #   | Script                          | What it does                                                                                                                                      |
| --- | ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| 01  | `01_setup_and_baseline.sql`     | Pre-flight checks, creates `ENROLLMENT_AUDIT` + sequence, runs the three baseline queries                                                         |
| 02  | `02_trg_support_pkg.sql`        | Creates `trg_support_pkg` and tests it (also checks `reg_util_pkg`)                                                                               |
| 03  | `03_validation_triggers.sql`    | `trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect`                                          |
| 04  | `04_audit_cascade_triggers.sql` | `trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, `trg_enrollments_maintenance` + the mutating-table experiment |
| 05  | `05_report_pkg_audit.sql`       | Adds `report_pkg.audit_report`                                                                                                                    |
| 06  | `06_go_live_test.sql`           | Tests G1–G18 in one transaction, then `ROLLBACK`                                                                                                  |
| 07  | `07_trigger_management.sql`     | Lists/disables/enables triggers, validity check, baseline again                                                                                   |

Requirements: the lab tables, `enrollment_seq`, and the Assignment 5 packages (`reg_util_pkg`
with `letter_grade` and `round_score`, and `report_pkg`) must already exist. Run the scripts as
the same user that owns the lab tables

> **Script 05 and Assignment 5:** `CREATE OR REPLACE PACKAGE report_pkg` replaces the whole
> package, so script 05 contains the four Assignment 5 subprograms (`tuition_for_credits`,
> `tuition_for_student`, `student_transcript`, `course_report`) unchanged, plus the new
> `audit_report`

## 3. Design overview

### Objects created

| Object                                     | Type                                                     | Rules                |
| ------------------------------------------ | -------------------------------------------------------- | -------------------- |
| `ENROLLMENT_AUDIT`, `ENROLLMENT_AUDIT_SEQ` | table + sequence                                         | R7                   |
| `trg_support_pkg`                          | package                                                  | all errors, R10 flag |
| `trg_students_validate`                    | BEFORE row, STUDENTS, INSERT/UPDATE                      | R1                   |
| `trg_enrollments_before_insert`            | BEFORE row, ENROLLMENTS, INSERT                          | R2, R3, R11          |
| `trg_enrollments_score`                    | BEFORE row, ENROLLMENTS, INSERT / UPDATE OF score, grade | R5, R6               |
| `trg_courses_protect`                      | BEFORE row, COURSES, DELETE / UPDATE OF max_students     | R9                   |
| `trg_enrollments_audit`                    | AFTER row, ENROLLMENTS, INSERT/UPDATE/DELETE             | R7                   |
| `trg_students_status_cascade`              | AFTER row (WHEN clause), STUDENTS, UPDATE OF status      | R8                   |
| `trg_enrollments_capacity`                 | AFTER statement, ENROLLMENTS, INSERT / UPDATE OF status  | R4                   |
| `trg_enrollments_maintenance`              | BEFORE statement, ENROLLMENTS, INSERT/UPDATE/DELETE      | R10                  |
| `report_pkg.audit_report`                  | procedure                                                | audit report         |

### Order in which the ENROLLMENTS triggers fire for an INSERT

1. `trg_enrollments_maintenance` – BEFORE STATEMENT (once)
2. `trg_enrollments_before_insert` – BEFORE ROW (defaults, active student, GPA rule)
3. `trg_enrollments_score` – BEFORE ROW (derives score/grade). It is declared with
   `FOLLOWS trg_enrollments_before_insert`, so this order is guaranteed, not left to chance.
4. The row is inserted and the foreign keys / constraints are checked.
5. `trg_enrollments_audit` – AFTER ROW (writes the audit row)
6. `trg_enrollments_capacity` – AFTER STATEMENT (once, counts Active enrollments per course)

Any error raised anywhere in this chain cancels the whole statement, including the audit row

### Design decisions

- **One error format.** Triggers never type an error number: they call
  `trg_support_pkg.raise_error(code, detail)`, so the message always looks like
  `ORA-20103: Course is full: CS202 has 26 of 25 seats taken`.
- **BEFORE vs AFTER.** Everything that changes or rejects the new row (cleaning, defaults,
  derived grade, validation) is BEFORE, because `:NEW` can only be modified there. The audit
  and the cascade are AFTER, because they must describe / react to what was really saved.
- **Audit table types.** `ENROLLMENT_AUDIT` is created with `CREATE TABLE … AS SELECT … WHERE 1=0`
  so the copied columns have exactly the same data types as `ENROLLMENTS`.
- **Capacity (R4) checks every course**, not only the course that was touched. That is simple and
  safe, but it means a course that is already over capacity (Baseline 2) would block every later
  enrollment insert until it is fixed.
- **Maintenance mode is per session.** The flag is a package variable, and package state lives in
  one database session. It is perfect for the test, but a real system would store the switch in a
  table so that every session sees it.
- **The cascade (R8) also fires the ENROLLMENTS triggers**, so a student suspension is blocked
  during maintenance mode and its changes appear in the audit table.
- **Extra constant.** `trg_support_pkg.c_min_gpa_500_level` (3.0) was added so that the GPA limit
  of R11 is not typed inside a trigger.

## 4. Baseline results (Phase 0, before any trigger existed)

| Query                                        | Rows returned |
| -------------------------------------------- | ------------- |
| 1. Grade mismatches (stored grade ≠ rule R5) | **13**        |
| 2. Courses over capacity                     | **0**         |
| 3. Formatting problems in STUDENTS           | **0**         |

The names and e-mails were already clean and no course was over capacity, so only the grades
were dirty: 13 graded enrollments had a stored grade that did not match their score (for
example enrollment 2: score 88 stored as A, should be B)

## 5. Go-Live test results (script 06)

All 18 tests printed PASS

| Test | Result | Observed output (short)                                                           |
| ---- | ------ | --------------------------------------------------------------------------------- |
| G1   | PASS   | 66 rows updated, grade mismatches now 0                                           |
| G2   | PASS   | stored as Jane / Doe / jane.doe@email.com / Active                                |
| G3   | PASS   | ORA-20101: Invalid student data: invalid e-mail address                           |
| G4   | PASS   | ORA-20101: Invalid student data: invalid status 'Expelled'                        |
| G5   | PASS   | enrollment 163 created, date 2026-11-28, status Active                            |
| G6   | PASS   | ORA-20109: GPA is too low for this course (CS501, student 1016 has 2.7)           |
| G7   | PASS   | 1 enrollment set to Dropped, 0 active left                                        |
| G8   | PASS   | ORA-20102: Student is not active (student 1049 has status Suspended)              |
| G9   | PASS   | capacity of course 115 set to 3 (it has 3 Active enrollments)                     |
| G10  | PASS   | ORA-20103: Course is full: ENG101 has 4 of 3 seats taken; rows before/after 71/71 |
| G11  | PASS   | ORA-20107: Capacity is too low (new capacity 2, 3 active)                         |
| G12  | PASS   | score 87.3 stored as 87.5, grade B                                                |
| G13  | PASS   | ORA-20104: Invalid score (105)                                                    |
| G14  | PASS   | ORA-20105: Grade cannot be changed on its own                                     |
| G15  | PASS   | ORA-20106: Course is in use (CS101 still has 9 enrollments)                       |
| G16  | PASS   | ORA-20108: Maintenance mode is on; switched off again afterwards                  |
| G17  | PASS   | I = 1, U = 68, D = 0 (expected U = 66 + 1 + 1)                                    |
| G18  | PASS   | 70 enrollments, 50 students, course 115 back to 35, 0 audit rows                  |

**Differences from the expected results in the assignment sheet, and why**

- The sheet expects 71 rows in G1, U = 73 in G17 and 75 enrollments in G18. My database has
  **70 enrollments, 66 of them graded**, so the numbers are 5 lower: G1 = 66, G17 = 66 + 1
  (cascade in G7) + 1 (G12) = 68, G18 = 70. The logic is the same; only the amount of lab data
  differs. G17 computes its expected value from G1 and G7 instead of hard-coding 73.
- G3 uses the e-mail `bad.email.example.com` (no `@`) instead of `jane.doe-at-email`; both are
  invalid for the same reason.
- Lines starting with `ORA-06512` and `ORA-04088` after a PASS are the error stack that
  `SQLERRM` returns in this Oracle version; the first line is the message produced by
  `raise_error`.

## 6. Questions

### Question 1 – Why is the capacity rule (R4) a statement-level trigger?

A row-level trigger on `ENROLLMENTS` that counts the Active enrollments of the course would be
reading `ENROLLMENTS` while `ENROLLMENTS` is being changed by the very statement that fired it.
Oracle protects the consistency of that read by raising **ORA-04091: table is mutating**. For a
single-row `INSERT … VALUES` Oracle usually lets the read through, but a multi-row
`INSERT … SELECT` fails. In the experiment at the end of script 04 I wrote the R4 check as a
row-level `BEFORE INSERT` trigger on ENROLLMENTS (temporary `trg_exp_capacity_row`, dropped
afterwards) and ran a multi-row `INSERT … SELECT`. Oracle answered
`ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`,
followed by ORA-06512 and ORA-04088. A statement-level `AFTER` trigger runs once, after all rows are in, when the table is no
longer mutating, so it can count safely, and by raising the error it undoes the whole statement.
It also gives the right answer for a statement that inserts several students into one course.

### Question 2 – Why is trigger management in a separate script (07) from the Go-Live test (06)?

`ALTER TRIGGER … DISABLE/ENABLE` is a DDL statement and Oracle issues an implicit `COMMIT` before
and after any DDL statement. If it were inside script 06, the test data would be committed in the
middle of the test and the final `ROLLBACK` (G18) could no longer restore the original state.
Script 06 therefore contains only DML and a single `ROLLBACK` at the end, and script 07 handles the
DDL. (Script 07 also leaves the audit trigger `ENABLED` again at the end.)

### Question 3 – Which checks in the Assignment 5 `registrar_pkg` became redundant?

The enrollment procedure of `registrar_pkg` checked before inserting that the student is
Active (R3), that the course still has a free seat (R4) and that a student has the GPA needed for
a 500-level course (R11). These three checks are now **redundant in effect**: the triggers
`trg_enrollments_before_insert` and `trg_enrollments_capacity` enforce them on every INSERT, even
one that bypasses the package, and the same goes for the defaults and the letter grade (R2, R5)

My answer is to **keep the checks in the procedure but not as the only protection**:

- The procedure can stop early and give the caller a clear, friendly message before any DML
  is attempted, and it can handle the failure (print, log, try another course).
- The trigger stays the safety net nobody can bypass, so correctness no longer depends on the
  procedure.
- What I would remove is duplicated _rule logic_: the procedure should not carry its own copy of
  the limits (3.0 GPA, capacity) because then two places have to be changed when a rule changes.
  It should call the shared constants/functions, or simply catch the trigger's error
  (`trg_support_pkg` codes -20102, -20103, -20109) and report it.
- The `COMMIT`/`ROLLBACK` control stays in the procedure, because triggers may not do it.

(Check this against your own `registrar_pkg` and name its actual procedures before submitting.)

## 7. Limits and known issues

- The capacity trigger scans all courses on every enrollment insert/status update (fine at this
  size, it would need a smarter design for a very large table)
- Maintenance mode is a session-level flag (see design decisions)
- Rule R5 treats a typed grade on `INSERT` by silently replacing it with the derived grade, and
  rejects only a grade-only `UPDATE`, as the rules table asks
- The Go-Live test is rolled back, so the legacy grade mismatches of Baseline 1 are still in the
  table after script 06 (the optional repair statement is in script 07, commented out)

## 8. Lessons learned and challenges

- **Level matters.** The capacity rule only works as a statement-level trigger. Seeing
  ORA-04091 myself made the mutating-table rule much clearer than reading about it
- **Order of triggers.** Two BEFORE ROW triggers on the same event have no guaranteed order
  unless you say so; `FOLLOWS` fixed that
- **DDL commits.** `ALTER TRIGGER` commits, which is why trigger management lives in its own
  script and why the test ends with a plain `ROLLBACK`
- **One place for errors.** Routing every error through `trg_support_pkg.raise_error` gave
  one message format and made the tests simple (compare `SQLCODE` with a constant)
- **Real data differs from the sheet.** My database has 70 enrollments instead of 75, so I had
  to compute the expected G17 value instead of hard-coding it
- **Challenges.** The sheet expects 71 rows in G1, U = 73 in G17 and 75 enrollments in G18
  but my database has 70 enrollments (66 of them graded) so my tests gave 66, 68 and 70
  My first attempt at the capacity rule (R4) was a row-level trigger on ENROLLMENTS that
  counted the Active enrollments of the course. When I tested it with a multi-row
  INSERT ... SELECT, Oracle raised ORA-04091 (table is mutating). At first I did not understand
  why a trigger could not read the table it was watching
