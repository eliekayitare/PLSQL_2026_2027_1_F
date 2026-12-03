# Assignment 6 Report

- **Student:** Uwamariya Henriette
- **Course:** INSY 8311 — Database Development with PL/SQL


## 1. Project Overview

In Assignments 4 and 5, I created procedures, functions, and packages (`registrar_pkg`, `reg_util_pkg`, `report_pkg`) to manage students, courses, and enrollments safely. However, if staff run plain SQL (`INSERT`, `UPDATE`, `DELETE`) directly on the tables, those procedures can be bypassed.

In Assignment 6, I moved key rules directly into the database using **triggers** (automatic PL/SQL blocks that run when table data changes), supported by:
- `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` (created in Phase 0) to record data changes on `ENROLLMENTS`.
- `trg_support_pkg` (created in Phase 1) to store standard error-code constants (`-20101` to `-20109`), format error messages via `raise_error`, and control maintenance mode (`set_maintenance_mode` / `is_maintenance_mode`).
- Reusing `reg_util_pkg` (`round_score` and `letter_grade`) and extending `report_pkg` (`audit_report`).


## 2. Project File Structure and Execution Order

Run scripts `01` through `07` in order on a clean lab database:

1. `01_setup_and_baseline.sql` — Creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ`, and runs the three baseline SQL checks before triggers exist.
2. `02_trg_support_pkg.sql` — Creates `trg_support_pkg` (specification and body) and runs the package verification tests.
3. `03_validation_triggers.sql` — Creates the four `BEFORE` row-level triggers (`trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect`).
4. `04_audit_cascade_triggers.sql` — Creates `trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, and `trg_enrollments_maintenance`.
5. `05_report_pkg_audit.sql` — Re-creates `report_pkg` (specification and body) with the `audit_report` procedure.
6. `06_go_live_test.sql` — Runs plain SQL tests `G1` through `G18` in one transaction, calls `report_pkg.audit_report`, then runs `ROLLBACK` and checks row counts.
7. `07_trigger_management.sql` — Lists triggers from `USER_TRIGGERS`, tests disabling/re-enabling `trg_enrollments_audit` with a rolled-back update, verifies `VALID` and `ENABLED` status, and re-runs the three baseline queries.

---

## 3. Phase 0 Baseline Row Counts

Before creating any triggers, I ran the three baseline queries in `01_setup_and_baseline.sql` and recorded these row counts:

- **Grade mismatches (Rule R5 check):** `13 rows
- **Capacity check (`Active` enrollments > `max_students`):** 0 rows
- **Student formatting check (email lowercase or first/last name proper case):** 0 rows

---

## 4. How the Triggers Work Together & `INSERT` Firing Order on `ENROLLMENTS`

### How the Components Connect
- **Triggers** watch `STUDENTS`, `COURSES`, and `ENROLLMENTS` whenever `INSERT`, `UPDATE`, or `DELETE` happens.
- **Validation & protection triggers** check rules or clean/fill `:NEW` values before changes are saved.
- **`trg_support_pkg`** provides the error constants and `raise_error` procedure so every trigger error has a consistent format without hardcoding `-2010x` numbers inside triggers.
- **`reg_util_pkg`** rounds scores (`round_score`) and converts scores to letter grades (`letter_grade`) so grading rules stay in one place.
- **`trg_enrollments_audit`** writes `'I'`, `'U'`, or `'D'` history rows into `ENROLLMENT_AUDIT`, and **`report_pkg.audit_report`** reads those audit rows to summarize activity.

### Firing Order for an `INSERT` on `ENROLLMENTS`
When a row is inserted into `ENROLLMENTS`, triggers fire in this order:
1. **`BEFORE` statement-level trigger (`trg_enrollments_maintenance`):** Runs once before the statement starts row processing to check if maintenance mode is ON (`-20108`).
2. **`BEFORE` row-level triggers (`trg_enrollments_before_insert`, `trg_enrollments_score`):** Run for each row being inserted to fill defaults (`enrollment_date`, `status`), check student status (`-20102`) and 500-level GPA (`-20109`), validate score range (`-20104`), round `:NEW.score`, and set `:NEW.grade`. *(Note: if multiple `BEFORE` row triggers exist on the same table and event, Oracle does not guarantee alphabetical order unless designed independently.)*
3. **`AFTER` row-level trigger (`trg_enrollments_audit`):** Runs after the row change is applied to insert an `'I'` audit record into `ENROLLMENT_AUDIT` with `:NEW` values.
4. **`AFTER` statement-level trigger (`trg_enrollments_capacity`):** Runs once after the statement finishes processing rows to check if any course now has more `'Active'` enrollments than `max_students` (`-20103`), rolling back the statement if full.

---

## 5. Design Decisions, Challenges, and Lessons Learned

### Key Design Decisions
- **Centralized error handling:** Every trigger calls `trg_support_pkg.raise_error` with a constant from `trg_support_pkg` so error codes and message formatting stay consistent.
- **No `COMMIT` or `ROLLBACK` inside triggers:** Triggers are part of the calling transaction, so transaction control stays outside triggers (such as `ROLLBACK` at the end of `06_go_live_test.sql`).
- **Reusing `reg_util_pkg`:** Calling `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` avoids duplicating score rounding and grading logic.

 ## Required Questions
## Question 1 (Phase 3): Rule R4 Inside a BEFORE Row Trigger vs. AFTER STATEMENT Trigger
•	What happens when I placed R4 inside trg_enrollments_before_insert (BEFORE row trigger) and ran INSERT ... SELECT: When I tested putting the capacity SELECT COUNT(*) check against ENROLLMENTS inside trg_enrollments_before_insert and executed a multi-row INSERT INTO enrollments ... SELECT ... statement, Oracle raised: ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it (followed by ORA-06512 and ORA-04088).
•	What ORA-04091 means: A table is "mutating" while a row-level trigger is executing for a DML statement that is actively modifying that same table. Oracle blocks a row trigger from querying or changing its own mutating table because other rows being changed by the same statement are not yet in a consistent final state.
•	Why the statement-level trigger (trg_enrollments_capacity) solves the problem: trg_enrollments_capacity is an AFTER STATEMENT trigger. It fires once after the entire INSERT or UPDATE OF status statement has finished modifying all rows. At that stage, ENROLLMENTS is no longer mutating, so a single GROUP BY / HAVING query safely counts all Active enrollments per course and raises -20103 (rolling back the entire statement) if any course is over capacity.
## Question 2 (Phase 5): ALTER TRIGGER as DDL and Uncommitted Session Changes
•	ALTER TRIGGER is a DDL (Data Definition Language) statement: In Oracle, executing any DDL statement (CREATE, ALTER, DROP, TRUNCATE) issues an implicit COMMIT both before and after the DDL runs.
•	What that means for uncommitted changes: Any uncommitted INSERT, UPDATE, or DELETE changes in the current session get permanently saved to the database as soon as ALTER TRIGGER executes, so a subsequent ROLLBACK cannot undo them.
•	Why trigger management is kept out of 06_go_live_test.sql: 06_go_live_test.sql runs all Go-Live tests inside one transaction and ends with ROLLBACK to verify in G18 that all test changes were undone cleanly. Putting ALTER TRIGGER inside 06_go_live_test.sql would implicitly commit those test changes and ruin the rollback verification.
## Question 3 (Phase 5): Redundant Checks in registrar_pkg After Triggers Enforce R3, R4, and R11
•	Which checks in registrar_pkg have become redundant: The procedural validation checks in Assignment 5's registrar_pkg (specifically inside the enrollment routine) that check whether a student has status 'Active' (R3), whether a course still has seats below max_students (R4), and whether a student has a GPA of at least 3.0 for a 500-level course (R11) are now duplicated by trg_enrollments_before_insert and trg_enrollments_capacity.

•	Whether I would remove them or keep them, and why: I chose to keep the checks in registrar_pkg as an application-layer check while keeping the triggers as the mandatory database-level guard. Keeping them in registrar_pkg gives callers immediate, clean feedback through the API before doing extra work, while the triggers guarantee that nobody can bypass R3, R4, or R11 using direct SQL in SQL Developer. (Alternatively, if strict single-source maintenance is preferred, they could be removed from registrar_pkg because the triggers raise the exact same trg_support_pkg errors.)

 ## Challenges Faced and Lessons Learned

•	Challenges: Avoiding mutating-table errors (ORA-04091) when validating course capacity across multiple rows, making sure error codes and formatting stayed consistent across every trigger, and understanding how missing table-level ID generation (ENROLLMENT_ID) affects plain INSERT tests like G5 and dependent tests (G12, G17).

•	Lessons Learned: Separating row-level checks from statement-level checks prevents mutating-table errors cleanly; centralizing constants and RAISE_APPLICATION_ERROR inside trg_support_pkg keeps trigger code short and readable; and running a full transaction test with ROLLBACK verifies business rules without polluting lab data.


