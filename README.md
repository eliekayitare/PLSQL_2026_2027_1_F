# Assignment 6 - Guarding the Registrar Data with Triggers

**Student:** Kenny Niyonshuti (29367)  
**Course:** INSY 8311, Database Development with PL/SQL  
**Branch name for class repository:** `29367_kenny_niyonshuti_assignment6`

## Run order and prerequisites

Use the same Oracle schema that contains `STUDENTS`, `COURSES`, `ENROLLMENTS`, and the Assignment 5 packages `reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg`, and `report_pkg`. Run scripts `01` through `07` in numeric order in an Oracle SQL Developer script worksheet with `SERVEROUTPUT` enabled. Scripts `01` through `05` create the audit storage, package, triggers, and extended report. Script `06` is a single rollback-only Go-Live transaction. Script `07` is separate because its `ALTER TRIGGER` commands are DDL.

| Script | Work |
|---|---|
| `01_setup_and_baseline.sql` | Create `ENROLLMENT_AUDIT` and sequence if absent; run the three baseline SQL queries. |
| `02_trg_support_pkg.sql` | Standard error codes, messages, maintenance flag, and package tests. |
| `03_validation_triggers.sql` | Student, enrollment, score, and course row validation. |
| `04_audit_cascade_triggers.sql` | Demonstrate ORA-04091, drop the demonstration trigger, then install audit, cascade, capacity, and maintenance triggers. |
| `05_report_pkg_audit.sql` | Recreate the Assignment 5 `report_pkg` with `audit_report`. |
| `06_go_live_test.sql` | Direct SQL attacks G1-G18, audit report, and rollback. |
| `07_trigger_management.sql` | Trigger inventory, audit disable/enable test, final validity, and baseline queries. |

## Baseline and observed results

I ran the three Phase 0 queries before installing the triggers. The grade-mismatch query returned **13 rows**. The over-capacity query returned **0 rows**, which is a valid clean result. The student formatting query returned **0 rows**. The schema had 75 enrollments, 50 students, and no audit rows. This means the score trigger had existing bad grades to repair in G1, while the capacity and formatting triggers mainly protect future changes.

The support package compiled with no errors. Two calls to `raise_error` returned the requested SQLCODEs, -20103 and -20101. The reused Assignment 5 utilities returned `letter_grade(87.5) = B` and `round_score(87.3) = 87.5`. All eight production triggers and the expanded `report_pkg` compiled with no errors.

| Test | Actual result |
|---|---|
| G1 | PASS: 71 graded rows updated; grade mismatches fell to 0 during the transaction. |
| G2 | PASS: Jane, Doe, `jane.doe@email.com`, Active. |
| G3 | PASS: ORA-20101 for invalid e-mail. |
| G4 | PASS: ORA-20101 for invalid `Expelled` status. |
| G5 | PASS: student 1010 enrolled in course 103 with today's date and Active status. The generated enrollment ID in the observed run was 161 on 6 December; the script obtains it from the sequence. |
| G6 | PASS: ORA-20109 for student 1016, GPA 2.7, and CS501. |
| G7 | PASS: student 1049's one Active enrollment became Dropped. |
| G8 | PASS: ORA-20102 for the now Suspended student. |
| G9 | PASS: course 115 capacity set to 3. |
| G10 | PASS: ORA-20103; ENG101 would have 4 Active enrollments in 3 seats. |
| G11 | PASS: ORA-20107; 2 seats would be below the 3 Active enrollments. |
| G12 | PASS: input score 87.3 stored as 87.5 with grade B. |
| G13 | PASS: ORA-20104 for score 105. |
| G14 | PASS: ORA-20105 for a grade-only change. |
| G15 | PASS: ORA-20106 for deleting CS101 with enrollments. |
| G16 | PASS: ORA-20108 while maintenance mode was on. |
| G17 | PASS: audit rows I=1, U=73, D=0. |
| G18 | PASS: after `ROLLBACK`, 75 enrollments, 50 students, course 115 at 35 seats, and 0 audit rows. |

The final baseline queries again returned 13 grade mismatches, 0 over-capacity courses, and 0 formatting mismatches. The G1 correction was deliberately rolled back with the other Go-Live changes. The management test disabled `trg_enrollments_audit`, updated enrollment 1, found the audit count stayed at 0, rolled back, and re-enabled the trigger. All eight triggers were ENABLED and VALID; the support package specification and body were VALID.

## How the triggers work together

For an `INSERT` into `ENROLLMENTS`, the **BEFORE STATEMENT** maintenance trigger runs first. If maintenance mode is on, the statement stops before any row changes. The **BEFORE ROW** insert trigger supplies a date and status, verifies that the student is Active, and checks the GPA rule for a 500-level course. The **BEFORE ROW** score trigger validates, rounds, and derives the grade. Oracle does not promise an order between those two same-timing row triggers; their work is independent. The **AFTER ROW** audit trigger records the final row values. The **AFTER STATEMENT** capacity trigger checks the completed statement using `GROUP BY` and `HAVING`. If it raises -20103, Oracle undoes the entire statement, including its audit rows.

An update from Active to Suspended on `STUDENTS` first passes the student validation trigger. The `trg_students_status_cascade` AFTER ROW trigger then updates that student's Active enrollments to Dropped. Those enrollment updates also fire maintenance, audit, and capacity triggers. A failure in any nested trigger undoes the originating student update as part of the same statement. There is no `COMMIT` or `ROLLBACK` inside a trigger or a procedure called by a trigger.

I used a private package Boolean for maintenance mode, so the flag is session-specific and cannot be changed by direct package-variable assignment. The shared `raise_error` procedure gives trigger failures consistent messages and codes. The audit table is transaction-bound: its rows disappear when the underlying DML rolls back. The sequence may advance despite rollback, which explains why a new enrollment ID is found programmatically rather than assumed.

## Questions, lessons, and challenges

**Question 1 - mutating table.** I first placed a capacity query in a temporary BEFORE ROW trigger on `ENROLLMENTS` and ran an `INSERT ... SELECT`. Oracle raised `ORA-04091: table ... ENROLLMENTS is mutating`, and the test printed PASS for SQLCODE -4091. A row trigger cannot read its own table while a multirow DML statement is changing it. I dropped that demonstration trigger. The production AFTER STATEMENT trigger waits until the statement's row work is complete, then reads the table once and can reject the entire over-capacity statement.

**Question 2 - DDL and rollback.** `ALTER TRIGGER` is DDL. Oracle implicitly commits pending DML before DDL, and the DDL itself is committed. If the audit disable/enable exercise were inside the Go-Live transaction, its implicit commit would prevent the final rollback from restoring the test data. That is why `07_trigger_management.sql` is separate and runs only after the rollback proof.

**Question 3 - overlapping package checks.** In Assignment 5, `registrar_pkg.can_enroll` checks whether a student is Active, whether seats are available, and whether GPA is high enough for an advanced course. Those checks overlap R3, R4, and R11, now enforced by triggers. I would keep them for early, readable rejection messages in the package interface, while treating the triggers as the final protection for direct SQL and other callers. The package's prior seat check is also helpful for a quick response, although only the statement-level trigger can enforce capacity against a completed SQL statement.

A practical challenge was ensuring audit totals stayed correct during the cascade and rejected statements. G1 supplied 71 update audit rows; the status cascade supplied one more, and G12 supplied one, for U=73. The successful G5 insert supplied I=1. Failed statements and G16 supplied no persistent audit rows. Another challenge was preserving the Assignment 5 report functions while adding the explicit outer cursor and parameterized inner cursor for `audit_report`.

## Submission status

The scripts, README, PDF, and screenshots are prepared in this `Assignment6` folder. This local workspace is not the class Git repository and has no class remote, so the required branch has **not** been pushed. Place this folder on the branch `29367_kenny_niyonshuti_assignment6` in the class repository and make incremental commits before pushing. Review this README and the PDF in your own words before submission, as the assignment brief requires a student-written account of the testing process.
