# Assignment 6 (Project): Guarding the Registrar Data — Triggers

**Student Name:** Diane Iradukunda  
**Student ID:** 20251SEN123  
**Course Code & Name:** INSY 8311 – Database Development with PL/SQL  
**Institution:** Adventist University of Central Africa (AUCA)  
**Git Branch:** `20251SEN123_diane_iradukunda_assignment6`  

---

## 1. Project Overview & Architecture

In Assignment 5, business rules were encapsulated inside PL/SQL packages (`reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg`, and `report_pkg`). However, anyone connecting directly to `XEPDB1` via SQL Developer and issuing plain `INSERT`, `UPDATE`, or `DELETE` statements could bypass those packages—leaving mixed-case e-mails, mismatched letter grades, unlogged changes, or over-enrolled courses.

Assignment 6 closes that gap by moving data-integrity rules **R1–R11** directly into the Oracle database engine using **8 triggers** backed by a new support package (`trg_support_pkg`), existing Assignment 5 utilities (`reg_util_pkg`, `reg_constants_pkg`), and an extended audit report (`report_pkg.audit_report`).

### Repository Structure
```text
Assignment6/
├── 01_setup_and_baseline.sql                  # Phase 0: ENROLLMENT_AUDIT table/sequence & baseline queries
├── 02_trg_support_pkg.sql                     # Phase 1: Central error codes (-20101..-20109) & maintenance mode
├── 03_validation_triggers.sql                 # Phase 2: 4 row-level BEFORE validation triggers (R1-R3, R5, R6, R9, R11)
├── 04_audit_cascade_triggers.sql              # Phase 3: Audit, status cascade, capacity & maintenance triggers (R4, R7, R8, R10)
├── 05_report_pkg_audit.sql                    # Phase 4: report_pkg extended with nested-cursor audit_report
├── 06_go_live_test.sql                        # Phase 5: Plain SQL attack test suite (G1-G18) + rollback verification
├── 07_trigger_management.sql                  # Phase 5: DBA trigger listing, disable/enable demo & post-test baseline
├── README.md                                  # Architecture guide, firing order, reflections & Q1-Q3 answers
└── 20251SEN123_diane_iradukunda_assignment6.pdf  # Complete code, screenshots & Go-Live actual results
```

---

## 2. Phase 0 SQL Baseline Results

Before creating any triggers, three plain SQL baseline queries were executed in `01_setup_and_baseline.sql` to measure initial data cleanliness:

1. **Grade Mismatches (Rule R5):** Returned **11 rows** (enrollments where the stored letter grade disagreed with the score-derived grade—for example, scores of `88.0`, `89.0`, `79.5`, `88.5`, `89.5`, `87.0`, `87.5` stored with incorrect letter grades). After running `UPDATE enrollments SET score = score WHERE score IS NOT NULL` in Go-Live test **G1**, all 71 graded rows were automatically recalculated by `trg_enrollments_score`, reducing mismatches to **0 rows**.
2. **Capacity Check (Rule R4):** Returned **0 rows** (empty result—no course initially exceeded its `max_students` seat cap).
3. **Student Formatting Check (Rule R1):** Returned **0 rows** (all 50 existing baseline student records already had proper-case names and lowercase e-mails).

---

## 3. How the Triggers Work Together & Exact Firing Order

The 8 triggers divide responsibilities cleanly across timing (`BEFORE` vs. `AFTER`) and granularity (`ROW` vs. `STATEMENT`):

* **`STUDENTS` Triggers:**
  * `trg_students_validate` (`BEFORE INSERT OR UPDATE`, Row): Normalizes names (`INITCAP(TRIM(...))`) and e-mails (`LOWER(TRIM(...))`), defaults `NULL` status to `'Active'`, and validates e-mail syntax and status domain (`-20101`, Rule **R1**).
  * `trg_students_status_cascade` (`AFTER UPDATE OF status`, Row with `WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')`): Automatically updates all `'Active'` enrollments for that student to `'Dropped'` (Rule **R8**), which in turn fires the `ENROLLMENTS` update and audit triggers.
* **`COURSES` Triggers:**
  * `trg_courses_protect` (`BEFORE DELETE OR UPDATE OF max_students`, Row): Blocks deletion of any course that still has enrollments (`-20106`) and blocks lowering `max_students` below the current number of `'Active'` enrollments (`-20107`, Rule **R9**).
* **`ENROLLMENTS` Triggers (Exact Firing Sequence for an `INSERT`):**
  When a plain SQL `INSERT INTO enrollments ...` executes, Oracle fires the `ENROLLMENTS` triggers in the following exact order:
  1. **`trg_enrollments_maintenance` (`BEFORE INSERT`, Statement-Level — Rule R10):** Fires first before any row is touched. If `trg_support_pkg.is_maintenance_mode` is `TRUE`, it immediately aborts the statement with `-20108`.
  2. **`trg_enrollments_before_insert` (`BEFORE INSERT`, Row-Level — Rules R2, R3, R11):** Fires for each inserted row. Fills default `enrollment_date` (`SYSDATE`) and `status` (`'Active'`), queries `STUDENTS` to confirm the student is `'Active'` (`-20102`), and queries `COURSES` to ensure 500-level courses require `GPA >= 3.0` (`-20109`).
  3. **`trg_enrollments_score` (`BEFORE INSERT`, Row-Level — Rules R5, R6):** Fires for each inserted row before the row is written to disk. Validates `score` is within `[0, 100]` (`-20104`), rounds it to the nearest `0.5` via `reg_util_pkg.round_score`, and computes `:NEW.grade` via `reg_util_pkg.letter_grade` (or sets `:NEW.grade := NULL` if `score` is `NULL`).
  4. **Row Insert & Integrity Constraints:** Oracle writes the normalized row into `ENROLLMENTS` and checks primary/foreign/unique keys.
  5. **`trg_enrollments_audit` (`AFTER INSERT`, Row-Level — Rule R7):** Fires immediately after each row succeeds and writes an `'I'` record with `:NEW` values, `USER`, and `SYSTIMESTAMP` into `ENROLLMENT_AUDIT`.
  6. **`trg_enrollments_capacity` (`AFTER INSERT`, Statement-Level — Rule R4):** Fires once after all rows of the statement are inserted. Runs a `GROUP BY ... HAVING` check across `COURSES` and `ENROLLMENTS`; if any course now exceeds `max_students`, raises `-20103` and rolls back the entire statement.

---

## 4. Design Decisions

* **Centralized Error Handling (`trg_support_pkg`):** Every trigger raises errors exclusively via `trg_support_pkg.raise_error(trg_support_pkg.c_err_..., detail)`. Zero hardcoded error numbers appear inside triggers, guaranteeing consistent `ORA-20101` through `ORA-20109` messages across the schema.
* **Encapsulated Maintenance Flag:** The `g_maintenance_mode` `BOOLEAN` variable is declared privately inside `trg_support_pkg` body (initialized to `FALSE`), so external sessions can only toggle it via `set_maintenance_mode` and read it via `is_maintenance_mode`.
* **Code Reuse from Assignment 5:** Triggers reuse `reg_util_pkg.round_score`, `reg_util_pkg.letter_grade`, and `reg_constants_pkg` constants (`c_status_active`, `c_min_gpa_500_level`, etc.) rather than duplicating grading thresholds.

---

## 5. Answers to Required README Questions

### Question 1: Mutating-Table Error (`ORA-04091`) in Rule R4
* **What happened when testing Rule R4 inside `trg_enrollments_before_insert`:** When a row-level `BEFORE INSERT` trigger queried `SELECT COUNT(*) FROM enrollments WHERE course_id = :NEW.course_id` during a multi-row `INSERT INTO enrollments ... SELECT ...` statement, Oracle raised **`ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`**.
* **What it means:** During a multi-row DML statement, Oracle modifies `ENROLLMENTS` row by row, leaving the table in a partially updated ("mutating") state until the statement completes. Oracle blocks row-level triggers from querying the same table mid-statement because the query results would be inconsistent and dependent on internal row-processing order.
* **Why the statement-level trigger solves it:** Moving Rule R4 into `trg_enrollments_capacity` (`AFTER INSERT OR UPDATE OF status ON enrollments` at **statement level**) ensures the check executes once *after* all rows in the statement have been applied and `ENROLLMENTS` is stable again. A single `GROUP BY ... HAVING COUNT(e.enrollment_id) > c.max_students` query safely inspects all courses and raises `-20103` to undo the entire statement if any course exceeded capacity.

### Question 2: `ALTER TRIGGER` DDL Behavior & Session Transactions
* **Why `ALTER TRIGGER` is kept out of `06_go_live_test.sql`:** `ALTER TRIGGER` is a **DDL (Data Definition Language)** statement. In Oracle, executing any DDL statement triggers an **implicit `COMMIT`** both immediately before and immediately after the DDL runs. If `ALTER TRIGGER` were placed inside `06_go_live_test.sql`, it would permanently commit all Go-Live test modifications (`G1`–`G16`) to the database and prevent the final `ROLLBACK` (`G18`) from restoring the original lab tables. Isolating trigger management in `07_trigger_management.sql` keeps the Go-Live test a clean, reversible transaction.

### Question 3: Redundant Validation Checks in Assignment 5's `registrar_pkg`
* **Which checks are now redundant:** Inside `registrar_pkg.can_enroll`, the checks verifying that a student is `'Active'` (Rule **R3**), that the course has available seats (Rule **R4**), and that 500-level courses require `GPA >= 3.0` (Rule **R11**) are now enforced automatically at the table level by `trg_enrollments_before_insert` and `trg_enrollments_capacity`. Likewise, score range validation (`0–100`), `0.5` rounding, and grade calculation inside `registrar_pkg.record_score` (Rule **R5**) are now enforced by `trg_enrollments_score`.
* **Should they be removed or kept?** **Keep them (Defense-in-Depth).** Retaining these checks inside `registrar_pkg` allows the application-layer API to return clean, structured `OUT` rejection statuses (`'Rejected: COURSE FULL'`) and record `ENROLL_REJECTED` entries in `REGISTRAR_LOG` without raising uncaught exceptions to callers using the package, while the database triggers guarantee that direct SQL edits outside the package are still blocked.

---

## 6. Challenges Faced & Lessons Learned

* **Challenges Faced:**
  1. **Stale Practice Trigger (`ORA-04098`):** During the first Go-Live run, test `G2` (`INSERT INTO students`) failed with `ORA-04098: trigger 'LECTURER.CHECK_STUDENT_MARKS' is invalid and failed re-validation` caused by an leftover practice trigger from an earlier chapter. Dropping `check_student_marks` resolved the conflict immediately.
  2. **`ROWNUM` Inside `HAVING` (`ORA-00979`):** Placing `ROWNUM = 1` directly inside the `HAVING` clause of `trg_enrollments_capacity` triggered `ORA-00979: not a GROUP BY expression`. Wrapping the `GROUP BY ... HAVING` query in an inline subquery and filtering `WHERE ROWNUM = 1` in the outer query resolved the issue cleanly.
* **Lessons Learned:**
  * Statement-level triggers are essential both for cross-row aggregate validation (avoiding `ORA-04091`) and for global guards like maintenance mode (failing fast once per statement).
  * Cascading triggers (`trg_students_status_cascade` updating `ENROLLMENTS`) automatically trigger downstream `ENROLLMENTS` audit triggers (`trg_enrollments_audit`), providing complete end-to-end auditability without extra code.