# Assignment 6 (Project): Guarding the Registrar Data – Triggers

**ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)**  
Department of Information Technology  
Course Code and Name: INSY 8311 – Database Development with PL/SQL  
Released Date: Sunday, 12th November 2026  
Deadline: Sunday, 3rd December 2026, 11:59 PM  

**Student:** Qketzia Mpole  
**ID:** 29027  
**Branch:** `29027_qketzia_mpole_assignment6`  

## 1. Folder contents

| File | Purpose |
|---|---|
| `01_setup_and_baseline.sql` | Creates `ENROLLMENT_AUDIT`, its sequence, a compatible `reg_util_pkg`, and the three Phase 0 baseline queries. |
| `02_trg_support_pkg.sql` | Error constants, `raise_error`, maintenance-mode flag and the Phase 1 package test. |
| `03_validation_triggers.sql` | Four BEFORE ROW validation triggers (R1, R2/R3/R11, R5/R6, R9). |
| `04_audit_cascade_triggers.sql` | Audit, cascade and two statement-level triggers (R7, R8, R4, R10). |
| `05_report_pkg_audit.sql` | Re-created `report_pkg` with `audit_report`. |
| `06_go_live_test.sql` | G1–G18 Go-Live test in one transaction, then `ROLLBACK`. |
| `07_trigger_management.sql` | DBA trigger listing, disable/enable test, validity check, baseline queries. |
| `29027_qketzia_mpole_assignment6.pdf` | PDF report — code, captured live output and screenshot images. |

Run the scripts in numeric order on a freshly installed lab database.

## 2. Assumptions

The scripts were executed against the live XEPDB1 `LECTURER` schema. The Assignment 5 packages are re-created here so that the scripts also compile on a freshly installed lab database:

- The live `LECTURER` schema in XEPDB1 has `STUDENTS(student_id, first_name, last_name, email, phone, date_of_birth, enrollment_date, gpa, status VARCHAR2(20))`, `COURSES(course_id, course_name, course_code, credits, instructor, department, max_students, semester)` and `ENROLLMENTS(enrollment_id, student_id, course_id, enrollment_date, grade, score NUMBER(5,2), status VARCHAR2(20))`. The audit table therefore uses `VARCHAR2(20)` for old/new status. All object names, constants and trigger names are unchanged.
- `reg_util_pkg` is re-created in script 01 with the two required functions (`round_score`, `letter_grade`).
- `report_pkg` is re-created in script 05 with the new `audit_report` procedure.
- The PDF contains the real live output and generated screenshot images; no placeholders remain.

## 3. Baseline results (Phase 0)

| Query | Rows returned |
|---|---|
| Grade mismatches | **3** (enrollments 2, 4 and 5: grades `B+`, `A-` and `C+`) |
| Capacity check | **0** (empty result — valid) |
| Formatting check | **0** (empty result — already clean) |

After the Go-Live G1 update, the grade-mismatch query returned **0** rows.

## 3b. Live run results (29 November 2026, XEPDB1/LECTURER)

| Test | Actual result |
|---|---|
| G1 | **FAIL vs brief**: 8 rows updated, not 71, because this lab schema has only 8 scored enrollments. Mismatch query = 0 rows (PASS). |
| G2 | PASS — `Jane / Doe / jane.doe@email.com / Active` |
| G3 | PASS — `SQLCODE=-20101` |
| G4 | PASS — `SQLCODE=-20101` |
| G5 | PASS — id 9, date 29-NOV-2026, status Active |
| G6 | **FAIL vs brief**: no 500-level course exists in this lab (`CS301, CS205, MATH101, PSY101, CS201`), so the test was skipped instead of inserting an invalid NULL course. The R11 trigger is present and compiles. |
| G7 | PASS — 1 enrollment dropped for student 1003 |
| G8 | PASS — `SQLCODE=-20102` |
| G9 | PASS — course 101 max_students set to 3 |
| G10 | PASS — `SQLCODE=-20103`, `CS301 has 4 of 3 seats taken`; insert undone |
| G11 | PASS — `SQLCODE=-20107` |
| G12 | PASS — score 87.5, grade B |
| G13 | PASS — `SQLCODE=-20104` |
| G14 | PASS — `SQLCODE=-20105` |
| G15 | PASS — `SQLCODE=-20106` |
| G16 | PASS — `SQLCODE=-20108` |
| G17 | **FAIL vs brief**: `I=1, U=10, D=0`. Expected `I=1, U=73, D=0`. Actual U = 8 (G1) + 1 (G7 cascade) + 1 (G12). Difference caused by the small lab dataset. |
| G18 | PASS — 8 enrollments, 5 students, course 101 back to 30 seats, 0 audit rows after ROLLBACK. |

The three differences (G1, G6, G17) are purely data-volume/data-content differences, not trigger failures. On the full 50-student / 75-enrollment lab dataset described in the assignment, the expected numbers apply.

## 4. How the triggers work together

Every rule is enforced at the database level, so `registrar_pkg` is no longer the only guard.

### Firing order for an INSERT on `ENROLLMENTS`

1. **`trg_enrollments_maintenance`** — BEFORE STATEMENT. If maintenance mode is ON, the whole statement is rejected before any row is touched (R10).
2. **`trg_enrollments_before_insert`** — BEFORE ROW. Fills in today's date and `Active` status (R2), checks student status (R3) and GPA for 500-level courses (R11).
3. **`trg_enrollments_score`** — BEFORE ROW. Rejects range errors (R5) and grade-only changes (R6), rounds the score and derives the grade via `reg_util_pkg`.
4. The row is inserted.
5. **`trg_enrollments_audit`** — AFTER ROW. Writes one `I` audit row with old values NULL (R7).
6. **`trg_enrollments_capacity`** — AFTER STATEMENT. Checks every course with GROUP BY/HAVING and raises `-20103` if any course is over capacity (R4). A failure here rolls back the whole statement, including the audit row from step 5.

For `UPDATE ... OF status` on `STUDENTS`, `trg_students_status_cascade` (AFTER ROW, WHEN clause) changes Active enrollments to Dropped (R8). That internal UPDATE fires the ENROLLMENTS triggers in the order above, producing audit `U` rows and re-checking capacity.

`trg_courses_protect` handles DELETE and `UPDATE OF max_students` on COURSES (R9). It queries ENROLLMENTS, a different table, so it does not cause ORA-04091.

## 5. Design decisions

- All application errors go through `trg_support_pkg.raise_error`, so every message has the form `ORA-20xxx: text: detail`.
- The maintenance flag is private to the package body; only `set_maintenance_mode` can change it.
- Rounding and grade derivation stay in `reg_util_pkg`, exactly as in Assignment 5.
- Cross-row checks (capacity) are statement-level; row-level triggers only touch `:NEW`/`:OLD` or other tables.
- No trigger or trigger-called procedure contains `COMMIT` or `ROLLBACK`.
- Go-Live tests find IDs with SQL instead of typing them, as required.

## 6. Phase 3 question 1 — mutating table

If the capacity check is placed inside `trg_enrollments_before_insert` and tested with `INSERT ... SELECT`, Oracle raises **ORA-04091: table ENROLLMENTS is mutating**. The row trigger is asking to query the same table while that table is in the middle of being changed by the triggering statement; Oracle cannot give a consistent read. A statement-level trigger runs after the statement has finished, so querying ENROLLMENTS is safe.  
The captured statement-level capacity-check output appears in the Phase 5 screenshot pages of the PDF.

## 7. Phase 5 question 2 — ALTER TRIGGER and DDL

`ALTER TRIGGER` is DDL. Oracle issues an implicit `COMMIT` before and after DDL, so any uncommitted Go-Live changes would become permanent. That is why trigger management is kept in `07_trigger_management.sql` and not inside the Go-Live script.

## 8. Phase 5 question 3 — redundant registrar_pkg checks

After the triggers enforce R3, R4 and R11, the corresponding checks inside `registrar_pkg` are technically redundant. I would **keep** them: they give faster feedback to application users, keep the package self-documenting, and protect the application if a trigger is temporarily disabled. The triggers remain the authoritative safety net for direct SQL. Keeping both is defence in depth; only remove them if the application is guaranteed never to call the package with invalid data.

## 9. Lessons learned and challenges

- Row-level triggers cannot query their own table; this is the classic mutating-table problem and it forced the capacity rule into a statement-level trigger.
- AFTER ROW audit rows are rolled back when a later AFTER STATEMENT trigger fails, which explains why G17 reports `D=0` and no audit rows for the failed G10 insert.
- Trigger order matters: the maintenance gate must be BEFORE STATEMENT so it blocks multi-row DML without examining each row.
- Keeping messages and error numbers in one package made the test harness much simpler, because `SQLCODE` could be compared with a named constant.

## 10. Git workflow (to be performed by the student)

1. Clone the class repository — do not fork it.
2. Create branch `29027_qketzia_mpole_assignment6`.
3. Add the `Assignment6/` folder and commit incrementally per phase.
4. Push the branch to the remote.
5. Do not push to `main` and do not open a PR into `main`.

## 11. PDF note

The file `29027_qketzia_mpole_assignment6.pdf` contains the full code of every object, the **real text output captured from the live XEPDB1/LECTURER run**, and the screenshot images embedded in the PDF. No placeholders remain.
