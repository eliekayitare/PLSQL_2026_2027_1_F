NAME: NIYOYITA Larissa Daniella
ID: 29556

                       Assignment 6: Guarding the Registrar Data — Triggers

## 1. Overview
This project extends the Registrar system (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, `DEPARTMENTS`, plus `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ`) in `XEPDB1` by moving core business rules (R1–R11) into database triggers and a supporting package (`trg_support_pkg`), reusing `reg_util_pkg` and `report_pkg` from Assignment 5. While package procedures protect data when called through the application layer, triggers enforce rules automatically even when rows are inserted, updated, or deleted directly with plain SQL.

Scripts are organized to execute sequentially in a clean lab schema:
* `01_setup_and_baseline.sql` — Creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` (Phase 0.1) and runs baseline data-quality queries (Phase 0.2)
* `02_trg_support_pkg.sql` — Defines error constants (`-20101` to `-20109`), `raise_error`, and maintenance-mode controls (`set_maintenance_mode` / `is_maintenance_mode`) (Phase 1)
* `03_validation_triggers.sql` — Implements `BEFORE` row-level triggers (`trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect`) (Phase 2)
* `04_audit_cascade_triggers.sql` — Implements audit, cascade, and statement-level triggers (`trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, `trg_enrollments_maintenance`) (Phase 3)
* `05_report_pkg_audit.sql` — Adds `report_pkg.audit_report` using an explicit outer cursor and a parameterized inner cursor loop (Phase 4)
* `06_go_live_test.sql` — Executes direct SQL tests `G1`–`G18` in a single transaction, prints the audit report, rolls back, and verifies state restoration (Phase 5.1)
* `07_trigger_management.sql` — Lists trigger metadata from `USER_TRIGGERS`, tests disabling/re-enabling `trg_enrollments_audit`, verifies validity/enabled status, and re-runs baseline queries (Phase 5.2)[cite: 1, 2, 3, 4, 5, 6, 7, 8]

---

## 2. How the Triggers Work Together & INSERT Firing Order on `ENROLLMENTS`
All triggers avoid `COMMIT` and `ROLLBACK`, delegate error raising to `trg_support_pkg.raise_error` using package constants, and reuse `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` so rounding and grade derivation stay centralized.

When a plain SQL `INSERT` runs on `ENROLLMENTS`, execution proceeds through these stages:
1. **BEFORE STATEMENT — `trg_enrollments_maintenance` (R10):** Checks `trg_support_pkg.is_maintenance_mode`. If maintenance mode is `TRUE`, the statement is rejected immediately with `-20108` (`c_err_maintenance_mode`) before any row work begins.
2. **BEFORE ROW — `trg_enrollments_before_insert` (R2, R3, R11):** Sets `:NEW.enrollment_date` to the current date if omitted and `:NEW.status` to `'Active'` if omitted; checks that the referenced student has `status = 'Active'` (raising `-20102` via `c_err_student_not_active` otherwise); and checks that if the course is a 500-level course, the student's GPA is at least `3.0` (raising `-20109` via `c_err_gpa_too_low` otherwise).
3. **BEFORE ROW — `trg_enrollments_score` (R5, R6):** Checks `INSERTING` / `UPDATING('GRADE')` / `UPDATING('SCORE')` so a grade cannot be modified without changing the score (`-20105` / `c_err_grade_change`), validates that a non-null score is between `0` and `100` (`-20104` / `c_err_invalid_score`), rounds `:NEW.score` via `reg_util_pkg.round_score`, and assigns `:NEW.grade` via `reg_util_pkg.letter_grade` (or `NULL` when score is `NULL`).
4. **DML & Constraint Enforcement:** Oracle applies the row change and evaluates table/foreign-key constraints.
5. **AFTER ROW — `trg_enrollments_audit` (R7):** Inserts a row into `ENROLLMENT_AUDIT` with action `'I'`, `NULL` old values, and the new `status`, `score`, and `grade` values, along with `USER` and `SYSTIMESTAMP`.
6. **AFTER STATEMENT — `trg_enrollments_capacity` (R4):** After the statement finishes modifying rows, runs a `GROUP BY` / `HAVING` query across active enrollments and `max_students`. If any course exceeds capacity, calls `trg_support_pkg.raise_error` with `c_err_course_full` (`-20103`), rolling back the entire statement.

Other cross-table interactions include:
* Updating a student's `status` from `'Active'` to another value fires `trg_students_status_cascade` (`AFTER ROW` with `WHEN` clause on `STUDENTS`), which sets that student's `'Active'` enrollments to `'Dropped'` and reports `SQL%ROWCOUNT`. Those updates on `ENROLLMENTS` fire `ENROLLMENTS` triggers (`trg_enrollments_score`, `trg_enrollments_audit`, `trg_enrollments_capacity`) as part of the same statement/transaction.
* Deleting a course or lowering `max_students` fires `trg_courses_protect` (`BEFORE ROW` on `COURSES`), raising `-20106` if enrollments exist or `-20107` if `max_students` drops below the count of `'Active'` enrollments[cite: 2, 3, 4, 5, 6].

---

## 3. Baseline & Go-Live Verification Summary
* **Phase 0 Baseline Queries:**
  * Grade mismatches (stored grade vs. `CASE` grade from score): `[Record initial row count; 0 rows after G1]`
  * Capacity check (`GROUP BY` / `HAVING` active enrollments > `max_students`): `[Record initial row count; note if empty]`
  * Formatting check (`LOWER` email / `INITCAP` first and last names): `[Record initial row count]`
* **Go-Live Test (`G1`–`G18`):** All tests were run as plain SQL statements inside one transaction, followed by `report_pkg.audit_report`, `ROLLBACK`, and post-rollback verification queries confirming 75 enrollments, 50 students, course 115 reset to 35 seats, and 0 audit rows in the final state. Any differences between expected and actual results observed during testing are noted in the PDF report[cite: 4, 7, 8].

---

## 4. Design Decisions

### Centralized Error Constants and Helper Package
Putting error-code constants (`c_err_*`), maintenance state (`is_maintenance_mode` / `set_maintenance_mode`), and `raise_error` inside `trg_support_pkg` keeps error codes consistent across every trigger, avoids hardcoded `-20xxx` literals inside trigger bodies, and prevents accidental `COMMIT` or `ROLLBACK` calls inside trigger code[cite: 3, 4, 5].

### Reusing Assignment 5 Packages
Calling `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` inside `trg_enrollments_score` avoids duplicating grading rules, while extending `report_pkg.audit_report` keeps reporting logic grouped with existing reporting code[cite: 4, 5, 6, 7].

### Separating Row-Level and Statement-Level Responsibilities
Row-level triggers handle per-row defaults, `:NEW` normalization/validation, and per-row audit logging, whereas statement-level triggers handle global state checks (`R10`) and multi-row aggregate checks (`R4`)[cite: 2, 5, 6, 7].

---

## 5. Required Questions (Phases 3 & 5)

### Question 1 (Phase 3.3): Capacity Check in a Row-Level Trigger vs. Statement-Level Trigger
Placing the capacity check (`R4`) inside `trg_enrollments_before_insert` and running a multi-row `INSERT ... SELECT` triggers `ORA-04091` (mutating table). During a multi-row statement on `ENROLLMENTS`, the table is actively mutating, so a row-level trigger on `ENROLLMENTS` cannot reliably query `ENROLLMENTS` to count rows across the table without risking inconsistent reads or mutating-state errors. Moving the check to `trg_enrollments_capacity` (`AFTER STATEMENT`) solves this because the statement's row changes are complete when the `GROUP BY` / `HAVING` query runs, and raising `c_err_course_full` (`-20103`) rolls back the entire statement cleanly[cite: 2, 3, 6].

### Question 2 (Phase 5.2): `ALTER TRIGGER` as DDL and Transaction Boundaries
`ALTER TRIGGER` (such as `ENABLE`, `DISABLE`, or `COMPILE`) is a Data Definition Language (DDL) statement. In Oracle, executing DDL automatically issues an implicit `COMMIT` for any uncommitted changes in the current session. Keeping trigger management in `07_trigger_management.sql` rather than inside `06_go_live_test.sql` ensures that `06_go_live_test.sql` can run all `G1`–`G18` test statements in a single transaction and perform a clean `ROLLBACK` to restore the pre-test data state[cite: 7, 8, 9].

### Question 3 (Phase 5.2): Redundant Checks in `registrar_pkg` (`R3`, `R4`, `R11`)
With triggers enforcing `R3` (student must be `'Active'`), `R4` (active enrollments cannot exceed `max_students`), and `R11` (500-level courses require GPA `>= 3.0`), duplicate checks in Assignment 5's `registrar_pkg` are no longer the sole line of defense. Keeping those package-level checks (or aligning their error handling with `trg_support_pkg`) provides early, clear feedback to callers of `registrar_pkg` and defense-in-depth, whereas removing them eliminates duplicate business logic at the cost of relying solely on trigger exceptions when called through the package[cite: 2, 4, 8].

---

## 6. Challenges Faced & Lessons Learned
* **Mutating-Table & Timing Boundaries:** Reinforced why aggregate queries over the target table belong in `AFTER STATEMENT` triggers rather than row-level triggers[cite: 3, 6].
* **Cascading Side Effects:** Observed how `trg_students_status_cascade` updating `ENROLLMENTS` to `'Dropped'` also triggers `ENROLLMENTS` row and statement triggers, making clean trigger design and `SQL%ROWCOUNT` tracking essential[cite: 6].
* **Cursor & Transaction Discipline:** Practiced combining an explicit outer cursor with a parameterized inner cursor `FOR` loop and `CASE` counters in `report_pkg.audit_report`, and verified transactional rollback behavior without DDL interference[cite: 7, 8, 9].