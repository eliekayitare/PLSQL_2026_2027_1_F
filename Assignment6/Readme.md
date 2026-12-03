# INSY 8311 — Assignment 6: Guarding the Registrar Data (Triggers)

* **Student Name:** Carmel Niyokwizigirwa
* **Student ID:** 29559
* **Course Code and name:** INSY 8311  Database Development with PL/SQL
* **Branch name:** `29559_Carmel_Niyokwizigirwa_Assignment6`

## 1. Project Overview & File Structure

In the previous assignment, I organized the Registrar Module into packages, which protected the data only when staff called those procedures. In this assignment, I moved the core business rules (R1–R11) directly into the Oracle database using row-level and statement-level triggers supported by `trg_support_pkg` and my Assignment 5 packages (`reg_util_pkg` and `report_pkg`), ensuring that direct SQL changes in SQL Developer or SQL*Plus are automatically validated and audited.

* `01_setup_and_baseline.sql` : Creates the `ENROLLMENT_AUDIT` table and `ENROLLMENT_AUDIT_SEQ` sequence, and captures baseline counts for grade mismatches, course capacities, and student formatting.
* `02_trg_support_pkg.sql` : Defines error constants (`-20101` to `-20109`), `raise_error`, and session maintenance mode controls.
* `03_validation_triggers.sql` : Implements row-level `BEFORE` validation triggers (`trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect`).
* `04_audit_cascade_triggers.sql` : Implements row-level `AFTER` audit and cascade triggers (`trg_enrollments_audit`, `trg_students_status_cascade`) and statement-level triggers (`trg_enrollments_capacity`, `trg_enrollments_maintenance`).
* `05_report_pkg_audit.sql` : Extends `report_pkg` with the `audit_report` procedure using an explicit outer cursor and a parameterized inner cursor `FOR` loop.
* `06_go_live_test.sql` : Executes the plain-SQL go-Live test suite (`G1`–`G18`) inside one rollbackable transaction and prints the audit report before rolling back.
* `07_trigger_management.sql` : Inspects `USER_TRIGGERS`, tests disabling and re-enabling `trg_enrollments_audit`, verifies all objects are `VALID` and `ENABLED`, and re-runs the Phase 0 baseline queries.

## 2. Phase 0 Baseline Results

| Baseline Query | Rows Returned | Observation |
| :--- | :--- | :--- |
| **1. Grade Mismatches** | 13 rows | Checked whether any graded enrollment had a stored grade that disagreed with Rule R5 |
| **2. Capacity Check** | 0 rows | Confirmed no course initially had more `'Active'` enrollments than `max_students` |
| **3. Student Formatting Check** | 0 rows  | Checked for mixed-case emails or unformatted `first_name` / `last_name` values |

## 4. Design Decisions

* **Centralized error handling:** I routed every trigger error through `trg_support_pkg.raise_error` with named constants (`c_err_*`) so error numbers (`-20101` to `-20109`) are never hardcoded inside triggers and messages stay consistent.
* **Reusing Assignment 5 work:** I called `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` instead of duplicating score-rounding or grade-mapping logic inside triggers.
* **Private maintenance state:** I kept `g_maintenance_mode` private inside `trg_support_pkg` body (`FALSE` by default) so callers toggle it only through `set_maintenance_mode` and read it via `is_maintenance_mode`.
* **Row vs. statement placement:** Per-row defaults/checks (`R1`, `R2`, `R5`, `R6`, `R9`, `R11`) sit in row-level triggers, while aggregate capacity checks (`R4`) run in an `AFTER STATEMENT` trigger to avoid mutating-table errors.

## 5. README Questions (Phases 3 & 5)

### Qn1. Mutating-Table Error (`ORA-04091`) in `trg_enrollments_before_insert` vs. Statement-Level Trigger
When I temporarily placed the capacity check (`GROUP BY` / `HAVING` over `ENROLLMENTS`) inside the row-level `trg_enrollments_before_insert` trigger and ran an `INSERT ... SELECT` statement, Oracle raised **`ORA-04091: table ...ENROLLMENTS is mutating, trigger/function may not see it`**. A row-level trigger cannot query the table currently being modified because rows are actively changing mid-statement and an aggregate read would see an inconsistent state. Putting the check in `trg_enrollments_capacity` (`AFTER STATEMENT`) solves this because it runs once after all rows of the statement have been processed.

### Qn2. `ALTER TRIGGER` as DDL and Why It Is Kept Out of `06_go_live_test.sql`
`ALTER TRIGGER` is a DDL statement, and Oracle implicitly commits before and after executing DDL. If `ALTER TRIGGER` were run inside `06_go_live_test.sql`, it would commit earlier test changes before `G18`, preventing `ROLLBACK` from cleanly restoring the tables to their starting state. Keeping trigger management in `07_trigger_management.sql` keeps the Go-Live test inside one rollbackable transaction.

### Qn3.: Redundant Checks in `registrar_pkg` After Adding Triggers  Remove or Keep?
With the triggers enforcing rules R3, R4, and R11, the matching checks inside `registrar_pkg.can_enroll` (`STUDENT NOT ACTIVE`, `COURSE FULL`, and `GPA TOO LOW`) are redundant at the database-enforcement level because the triggers will block invalid inserts anyway. I would **keep** them in `registrar_pkg` as defense-in-depth so calls through `enroll_student` still return clear `OUT p_message` strings and record `'ENROLL_REJECTED'` rows in `REGISTRAR_LOG` cleanly, while the triggers protect the tables when someone uses plain SQL.

## 6. Challenges Faced & Lessons Learned

### Challenges Faced
* **Capturing every required screenshot:** Gathering code and output screenshots for every phase—including the temporary `ORA-04091` test and every Go-Live step—required careful tracking.
* **Keeping scripts aligned across edits:** Updating column names or output details across multiple scripts (`03`–`07`) required checking that all scripts still ran cleanly in sequence from `01` to `07`.
* **Protecting the rollback boundary:** Making sure `06_go_live_test.sql` stayed free of DDL statements so `ROLLBACK` at `G18` cleanly reverted all test changes.

### Lessons Learned
* **Triggers enforce rules across all entry points:** Putting validation and auditing directly on the tables protects data even when someone bypasses packages in SQL Developer.
* **Statement-level triggers fit cross-row rules:** Testing the mutating-table error clarified why aggregate checks belong in `AFTER STATEMENT` triggers rather than row-level triggers.
* **Separating DDL from DML tests prevents accidental commits:** Keeping `ALTER TRIGGER` outside the Go-Live test preserves clean transaction rollbacks.