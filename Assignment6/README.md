# Assignment 6: Guarding the Registrar Data — Database Triggers

**Course:** INSY 8311 — Database Development with PL/SQL    
**Student Name:** TUYUMVIRE Elissa  
**Student ID:** 29736    
**Branch:** `29736_elissa_tuyumvire_assignment6`  

---

## 1. Project Overview

In Assignment 5, business rules for the AUCA Registrar System were encapsulated inside PL/SQL packages (`reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg`, and `report_pkg`). However, package-level procedures can still be bypassed if a user or external script executes direct `INSERT`, `UPDATE`, or `DELETE` statements against the underlying tables.

Assignment 6 closes that gap by implementing **8 database triggers** across `STUDENTS`, `COURSES`, and `ENROLLMENTS`, backed by a centralized error-handling and maintenance-mode package (`trg_support_pkg`), a persistent audit table (`ENROLLMENT_AUDIT`), and an extended audit reporting procedure (`report_pkg.audit_report`). Together, these objects enforce **Rules R1 through R11** automatically at the database engine level.

---

## 2. Repository Structure (`Assignment6/`)

| File | Phase | Description |
| :--- | :---: | :--- |
| `01_setup_and_baseline.sql` | Phase 0 | Creates `ENROLLMENT_AUDIT` table and `ENROLLMENT_AUDIT_SEQ` sequence; runs 3 pre-trigger SQL baseline queries. |
| `02_trg_support_pkg.sql` | Phase 1 | Defines standardized error codes (`-20101` to `-20109`), `raise_error`, and session maintenance mode (`R10`). |
| `03_validation_triggers.sql` | Phase 2 | Implements 4 row-level `BEFORE` validation triggers (`R1`, `R2`, `R3`, `R5`, `R6`, `R9`, `R11`). |
| `04_audit_cascade_triggers.sql` | Phase 3 | Implements audit logging (`R7`), student status cascade (`R8`), statement-level capacity check (`R4`), and maintenance lock (`R10`). |
| `05_report_pkg_audit.sql` | Phase 4 | Extends `report_pkg` with `audit_report(p_since)` using nested cursors and `CASE` action counters. |
| `06_go_live_test.sql` | Phase 5.1 | Executes end-to-end direct-SQL validation tests `G1`–`G18` inside a single transaction, prints the audit report, and executes `ROLLBACK`. |
| `07_trigger_management.sql` | Phase 5.2 | Inspects `USER_TRIGGERS`, tests `DISABLE`/`ENABLE` behavior with rollback, verifies `VALID`/`ENABLED` states, and re-runs baseline queries. |
| `README.md` | Documentation | Complete architectural documentation, trigger execution matrix, baseline summary, and answers to assignment questions. |

---

## 3. Business Rules & Trigger Architecture

### 3.1 Summary of Implemented Triggers

| Trigger Name | Table | Timing & Level | Triggering Event(s) | Rules Enforced | Error Code(s) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `trg_students_validate` | `STUDENTS` | `BEFORE` Row | `INSERT OR UPDATE` | **R1:** Trims/title-cases names, lowercases/validates email, defaults `status` to `'Active'`, validates allowed status values. | `-20101` |
| `trg_students_status_cascade` | `STUDENTS` | `AFTER` Row (`WHEN` clause) | `UPDATE OF status` | **R8:** Cascades status transition from `'Active'` to non-active by setting student's `'Active'` enrollments to `'Dropped'`. | — |
| `trg_courses_protect` | `COURSES` | `BEFORE` Row | `DELETE OR UPDATE OF max_students` | **R9:** Blocks deleting courses with existing enrollments; blocks lowering `max_students` below active enrollment count. | `-20106`, `-20107` |
| `trg_enrollments_maintenance` | `ENROLLMENTS` | `BEFORE` Statement | `INSERT OR UPDATE OR DELETE` | **R10:** Blocks all DML on `ENROLLMENTS` when `trg_support_pkg.is_maintenance_mode` is `TRUE`. | `-20108` |
| `trg_enrollments_before_insert` | `ENROLLMENTS` | `BEFORE` Row | `INSERT` | **R2, R3, R11:** Defaults `enrollment_date` (`SYSDATE`) and `status` (`'Active'`); verifies student is `'Active'`; enforces `GPA >= 3.0` for 500-level courses. | `-20102`, `-20109` |
| `trg_enrollments_score` | `ENROLLMENTS` | `BEFORE` Row | `INSERT OR UPDATE OF score, grade` | **R5, R6:** Rejects direct `grade` edits without `score`; validates `0 <= score <= 100`; rounds to nearest `0.5` and derives letter grade via `reg_util_pkg`. | `-20104`, `-20105` |
| `trg_enrollments_audit` | `ENROLLMENTS` | `AFTER` Row | `INSERT OR UPDATE OR DELETE` | **R7:** Records `'I'`, `'U'`, or `'D'` audit entries with old/new status, score, grade, `USER`, and `SYSTIMESTAMP` into `ENROLLMENT_AUDIT`. | — |
| `trg_enrollments_capacity` | `ENROLLMENTS` | `AFTER` Statement | `INSERT OR UPDATE OF status` | **R4:** Verifies no course exceeds `max_students` for `'Active'` enrollments after statement completion. | `-20103` |

### 3.2 Standardized Error Codes (`trg_support_pkg`)

* `-20101` (`c_err_invalid_student`): Invalid email syntax or disallowed student status (`R1`).
* `-20102` (`c_err_student_not_active`): Attempt to enroll a student whose status is not `'Active'` (`R3`).
* `-20103` (`c_err_course_full`): Active enrollments exceed `courses.max_students` (`R4`).
* `-20104` (`c_err_invalid_score`): Score outside the valid `[0, 100]` range (`R5`).
* `-20105` (`c_err_grade_change`): Attempt to insert or update `grade` directly without deriving it from `score` (`R6`).
* `-20106` (`c_err_course_in_use`): Attempt to delete a course that still has enrollment records (`R9`).
* `-20107` (`c_err_capacity_too_low`): Attempt to lower `max_students` below current active enrollment count (`R9`).
* `-20108` (`c_err_maintenance_mode`): Attempt to modify `ENROLLMENTS` while maintenance mode is enabled (`R10`).
* `-20109` (`c_err_gpa_too_low`): Attempt to enroll in a 500-level course with `GPA < 3.0` (`R11`).

### 3.3 Trigger Execution Order on `ENROLLMENTS`

When a DML statement executes against `ENROLLMENTS`, Oracle fires the four triggers on that table in the following deterministic sequence:

1. **`BEFORE` Statement (`trg_enrollments_maintenance`)** — Immediately aborts if maintenance mode is active (`R10`).
2. **`BEFORE` Row (`trg_enrollments_before_insert`, `trg_enrollments_score`)** — Populates defaults, validates student status/GPA (`R2`, `R3`, `R11`), validates/rounds scores, and computes letter grades (`R5`, `R6`).
3. **`AFTER` Row (`trg_enrollments_audit`)** — Captures finalized `:OLD` and `:NEW` column values into `ENROLLMENT_AUDIT` (`R7`).
4. **`AFTER` Statement (`trg_enrollments_capacity`)** — Validates course seat limits across the table (`R4`); if violated, raises `-20103` and rolls back the entire statement (including step 3's audit rows).

---

## 4. SQL Baseline & Verification Summary

### 4.1 Baseline Checks (`01_setup_and_baseline.sql` vs. `07_trigger_management.sql`)

| Baseline Query | Purpose | Pre-Trigger Observation | Post-Trigger Verification (`G1` / Phase 5.2) |
| :--- | :--- | :--- | :--- |
| **Baseline 1:** Grade Mismatch Check | Detects non-null scores where stored `grade` disagrees with `ROUND(score * 2) / 2` mapping (`R5`). | Existing legacy grade mismatches present across the 71 graded rows (out of 75 total enrollments). | **0 rows** after `UPDATE enrollments SET score = score WHERE score IS NOT NULL` (`G1` updated all 71 graded rows). |
| **Baseline 2:** Course Capacity Check | Detects courses where `COUNT(Active enrollments) > max_students` (`R4`). | **0 rows** (all courses within capacity at baseline). | **0 rows** (preserved and actively guarded by `trg_enrollments_capacity`). |
| **Baseline 3:** Student Formatting Check | Detects non-lowercase emails or non-`INITCAP` names (`R1`). | Legacy unformatted student records identified prior to trigger deployment. | All new/updated rows automatically normalized (`Jane / Doe / jane.doe@email.com` in `G2`). |

### 4.2 Go-Live Test Suite Summary (`06_go_live_test.sql`)

All **18 test cases (`G1`–`G18`)** passed using plain SQL statements without calling `registrar_pkg`:

* **Data Normalization & Defaults (`G1`, `G2`, `G5`, `G12`):** Recalculated all 71 graded rows (`0` mismatches), normalized student names/emails, defaulted enrollment dates/statuses, and rounded `87.3` to `87.5` (`B`).
* **Constraint & Rule Enforcement (`G3`, `G4`, `G6`, `G8`, `G10`, `G11`, `G13`, `G14`, `G15`, `G16`):** Verified every custom `ORA-20101` through `ORA-20109` exception under invalid data, full courses, GPA prerequisites, direct grade tampering, course deletion, and maintenance mode.
* **Cascading & Transaction Atomicity (`G7`, `G9`, `G17`, `G18`):** Verified `Suspended` status cascade to `Dropped`, confirmed audit counts (`I = 1, U = 73, D = 0`), printed `report_pkg.audit_report`, and verified `ROLLBACK` restored exact baseline counts (`75` enrollments, `50` students, `course 115` at `35` seats, `0` audit rows).

---

## 5. Answers to Assignment Questions

### Question 1 (Phase 3): Why does enforcing Rule R4 (course capacity) inside a row-level trigger on `ENROLLMENTS` fail with `ORA-04091`, and how does a statement-level `AFTER` trigger resolve it?

* **Cause of `ORA-04091` (Mutating Table Error):** When a row-level trigger (`FOR EACH ROW`) fires during an `INSERT` or `UPDATE` on `ENROLLMENTS`, Oracle marks `ENROLLMENTS` as *mutating* (actively in the middle of row modifications). If the trigger executes a `SELECT COUNT(*)` against `ENROLLMENTS` to check how many active students are enrolled in the course, Oracle raises `ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`. Oracle enforces this restriction because during multi-row DML statements, row-level queries against the same table would observe inconsistent, partially applied intermediate states depending on row processing order.
* **Statement-Level Solution (`trg_enrollments_capacity`):** Moving the capacity check to an `AFTER INSERT OR UPDATE OF status ON enrollments` **statement-level** trigger (without `FOR EACH ROW`) resolves the error because statement-level triggers fire *after* all rows affected by the SQL statement have been modified and the table is once again in a consistent, non-mutating state. At that point, `trg_enrollments_capacity` safely joins `COURSES` and `ENROLLMENTS` to detect any course where `COUNT(Active enrollments) > max_students`. If a violation is found, `trg_support_pkg.raise_error(-20103, ...)` raises an unhandled exception, causing Oracle to automatically roll back the entire triggering statement (including any `AFTER` row-level audit records inserted during that statement).

---

### Question 2 (Phase 5 — Test `G17`): Why does `ENROLLMENT_AUDIT` contain `I = 1`, `U = 73`, and `D = 0` at the end of the Go-Live test run (`06_go_live_test.sql`)?

The exact counts (`I = 1`, `U = 73`, `D = 0`) reflect only the DML statements on `ENROLLMENTS` that completed successfully without being rejected or rolled back:

1. **Inserts (`I = 1`):**
   * **Test `G5` (+1):** Successfully inserted 1 enrollment (`student_id = 1010`, `course_id = 103`), firing `trg_enrollments_audit` (`action = 'I'`).
   * **Tests `G6` and `G8` (0):** Rejected in `trg_enrollments_before_insert` (`-20109` GPA too low and `-20102` student not active) before reaching the `AFTER INSERT` trigger.
   * **Test `G10` (0):** Initially inserted row-by-row, then rejected by the statement-level `trg_enrollments_capacity` trigger (`-20103` course full), which rolled back the entire statement—undoing both the row in `ENROLLMENTS` and its entry in `ENROLLMENT_AUDIT`.
2. **Updates (`U = 73`):**
   * **Test `G1` (+71):** `UPDATE enrollments SET score = score WHERE score IS NOT NULL` updated all **71** graded enrollments in the database, generating 71 `'U'` audit rows.
   * **Test `G7` (+1):** Updating `student_id = 1049` to `'Suspended'` fired `trg_students_status_cascade`, which updated **1** active enrollment to `'Dropped'`, generating 1 `'U'` audit row.
   * **Test `G12` (+1):** Updating the `G5` enrollment's score to `87.3` succeeded (`87.5`, grade `'B'`), generating 1 `'U'` audit row.
   * **Tests `G13` and `G14` (0):** Both updates were rejected in `trg_enrollments_score` (`-20104` invalid score and `-20105` direct grade modification) before any update occurred.
   * **Total Updates:** `71 + 1 + 1 = 73`.
3. **Deletes (`D = 0`):**
   * The only `DELETE` attempt on `ENROLLMENTS` occurred in **Test `G16`** while maintenance mode was enabled (`TRUE`). The `BEFORE DELETE` statement-level trigger `trg_enrollments_maintenance` raised `-20108` immediately, preventing any row deletion and producing `0` `'D'` audit records.

---

### Question 3 (Phase 5.2): How does trigger-based enforcement compare with Assignment 5's package-based enforcement, and what operational risk arises when disabling a trigger (`ALTER TRIGGER ... DISABLE`)?

* **Packages vs. Database Triggers:**
  * **Package Enforcement (Assignment 5):** Business logic inside `registrar_pkg` only protects data when users or applications go through the package's public procedures. Anyone with direct SQL privileges can bypass `registrar_pkg` using standalone `INSERT`, `UPDATE`, or `DELETE` statements—potentially inserting unrounded scores, over-enrolling courses, or altering grades without logging.
  * **Trigger Enforcement (Assignment 6):** Triggers bind directly to the database tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`) and execute automatically for *every* DML operation regardless of the client tool, script, or application layer. Together, packages provide clean application workflows while triggers guarantee unbypassable data integrity and auditing at the storage layer.
* **Operational Risk of Disabling Triggers:**
  * As demonstrated in `07_trigger_management.sql` (`ALTER TRIGGER trg_enrollments_audit DISABLE`), disabling a trigger causes Oracle to execute DML statements without firing that trigger. If an audit trigger is left disabled, modifications occur with zero accountability or trace in `ENROLLMENT_AUDIT`; if a validation trigger is disabled, corrupt or rule-violating data can enter the tables silently. Therefore, disabling triggers should be restricted to controlled DBA maintenance windows, followed immediately by `ALTER TRIGGER ... ENABLE` and verification in `USER_TRIGGERS` (`STATUS = 'ENABLED'`).

---

## 6. Execution & Verification Instructions

To reproduce the complete Assignment 6 build in Oracle `XEPDB1` (`lecturer` user):

1. Run `@01_setup_and_baseline.sql` to create `ENROLLMENT_AUDIT`, `ENROLLMENT_AUDIT_SEQ`, and capture baseline metrics.
2. Run `@02_trg_support_pkg.sql` to compile and verify `trg_support_pkg`.
3. Run `@03_validation_triggers.sql` to compile the four `BEFORE` row-level validation triggers.
4. Run `@04_audit_cascade_triggers.sql` to compile the audit, cascade, capacity, and maintenance triggers.
5. Run `@05_report_pkg_audit.sql` to update `report_pkg` with `audit_report`.
6. Run `@06_go_live_test.sql` (full script via `F5` in VS Code) to execute tests `G1`–`G18`, review the audit report, and roll back test DML.
7. Run `@07_trigger_management.sql` to confirm all 8 triggers are `ENABLED`, all packages are `VALID`, and baseline queries confirm database integrity.