# Assignment 6: Guarding the Registrar Data — Triggers

- **Student:** Iribagiza Benitha Laura (ID: 29594)
- **Course:** INSY 8311 — Database Development with PL/SQL
- **Database:** Oracle (`XEPDB1`, `LECTURER` schema)
- **Branch:** `29594_benitha_laura_iribagiza_assignment6`

---

## 1. Project Overview

In Assignments 4 and 5, I created procedures, functions, and packages (`registrar_pkg`, `reg_util_pkg`, `report_pkg`) to manage students, courses, and enrollments safely. However, if staff run plain SQL (`INSERT`, `UPDATE`, `DELETE`) directly on the tables, those procedures can be bypassed.

In Assignment 6, I moved key rules directly into the database using **triggers** (automatic PL/SQL blocks that run when table data changes), supported by:
- `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` (created in Phase 0) to record data changes on `ENROLLMENTS`.
- `trg_support_pkg` (created in Phase 1) to store standard error-code constants (`-20101` to `-20109`), format error messages via `raise_error`, and control maintenance mode (`set_maintenance_mode` / `is_maintenance_mode`).
- Reusing `reg_util_pkg` (`round_score` and `letter_grade`) and extending `report_pkg` (`audit_report`).

---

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

### Challenges Faced & What I Learned
- **Challenge 1 — Compiler error (`PLS-00201` on `C.COURSE_CODE`) in `trg_enrollments_capacity` (Section 3.3):** While compiling `trg_enrollments_capacity`, I declared variables using `c.course_code%TYPE` and `c.max_students%TYPE` in the `DECLARE` section, which caused `PLS-00201: identifier 'C.COURSE_CODE' must be declared` because `c` was only a table alias inside the `SELECT` query rather than a declared variable or table name. Changing the variable declarations to `courses.course_code%TYPE` and `courses.max_students%TYPE` fixed the compilation error so the trigger compiled cleanly.
- **Challenge 2 — Avoiding mutating-table errors (`ORA-04091`) and verifying rollback state:** When testing Rule R4 with a temporary row-level trigger during an `INSERT ... SELECT`, Oracle raised `ORA-04091` because a row-level trigger cannot query the same table (`ENROLLMENTS`) while it is actively changing. Moving the capacity check to an `AFTER` statement-level trigger (`trg_enrollments_capacity`) solved this, and running `ROLLBACK` at the end of the Go-Live test restored the data back to 75 enrollments, 50 students, course 115 at 35 seats, and 0 audit rows.
- **Lessons Learned:** Using `BEFORE` row-level triggers lets you clean or default `:NEW` values and block invalid rows early, while `AFTER` row or statement triggers are better for auditing, cascading changes, and multi-row checks like course capacity without hitting `ORA-04091`. I also learned how helpful `ROLLBACK` and separate test scripts are for safely testing changes in a transaction and keeping trigger management (`ALTER TRIGGER`) separate from test rollbacks.
```[cite: 31, 96, 99, 107, 108, 109, 122]


---

## 6. Answers to Required Questions

### README Question 1 (Mutating Table `ORA-04091` and Statement-Level Capacity Check)
- **What happened in my test:** I disabled `trg_enrollments_capacity`, created a temporary `BEFORE INSERT ... FOR EACH ROW` trigger (`trg_test_r4_mutating`) that queried `ENROLLMENTS` to count active seats, and ran an `INSERT ... SELECT` statement on `ENROLLMENTS` (as shown in the `ORA-04091` screenshot). Oracle stopped the statement with `ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`, then I rolled back, dropped the temporary trigger, and re-enabled `trg_enrollments_capacity`.
- **What `ORA-04091` means:** A row-level (`FOR EACH ROW`) trigger on `ENROLLMENTS` cannot query or modify `ENROLLMENTS` while a statement is actively changing that same table, because the rows being changed are in a transitional ("mutating") state and a row-level query could see inconsistent data or cause infinite recursion.
- **Why a statement-level trigger solves it:** `trg_enrollments_capacity` is an `AFTER INSERT OR UPDATE OF status` **statement-level** trigger (no `FOR EACH ROW`). It fires once *after* the entire SQL statement has finished changing rows, when `ENROLLMENTS` is no longer mutating, so it can safely run `GROUP BY ... HAVING` and raise `c_err_course_full` (`-20103`) to undo the statement if a course exceeds `max_students`.

### README Question 2 (`ALTER TRIGGER` as DDL and Why It Is Kept Out of the Go-Live Test Script)
- **Effect of DDL (`ALTER TRIGGER`):** In Oracle, `ALTER TRIGGER` is a Data Definition Language (DDL) statement. Executing any DDL statement causes Oracle to **implicitly commit** any uncommitted changes in the current session before and/or after the DDL runs.
- **Why it is kept out of `06_go_live_test.sql`:** The Go-Live test runs tests `G1–G17` in a single transaction and then uses `ROLLBACK` in `G18` to restore the database to its original state without leaving test data behind. Putting `ALTER TRIGGER` inside `06_go_live_test.sql` would auto-commit test changes and break a clean `ROLLBACK` back to the initial state, which is why trigger management is placed in its own separate script (`07_trigger_management.sql`).

### README Question 3 (Redundant Checks in Assignment 5 `registrar_pkg` vs. Rules R3, R4, and R11)
- **Which checks overlap:** Checks in `registrar_pkg` that verify whether a student is `'Active'` (R3), whether a course still has available seats / won't exceed `max_students` (R4), and whether a student meets the `3.0` GPA requirement for 500-level courses (R11) now overlap with `trg_enrollments_before_insert` and `trg_enrollments_capacity`.
- **Keep or remove, and why:** I would **keep** them as lightweight pre-checks in `registrar_pkg` (while letting the triggers act as the mandatory database-level safety net). Keeping clear checks in `registrar_pkg` lets application callers get friendly procedure-level messages early, while the triggers guarantee that direct SQL (`INSERT`, `UPDATE`, `DELETE`) outside the package can never bypass R3, R4, or R11. (Alternatively, if the team wants a single source of truth without duplicate logic, removing duplicate checks from `registrar_pkg` and letting the triggers handle them avoids updating the same rule in two places.)


