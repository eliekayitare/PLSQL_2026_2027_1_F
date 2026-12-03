# Assignment 6 (Project): Guarding the Registrar Data - Triggers

**Student Name:** Cyuzuzo Lydivine  
**Student ID:** 29670  
**Branch:** `29670_cyuzuzo_lydivine_assignment6`  
**Course:** INSY 8311 — Database Development with PL/SQL  
**Database Environment:** Oracle XE (`XEPDB1`) as `LECTURER`  

---

## 1. Project Overview

**Guarding the Registrar Data** closes the direct-DML security gap left open when staff edit `STUDENTS`, `ENROLLMENTS`, or `COURSES` directly in SQL Developer instead of going through `REGISTRAR_PKG`. By enforcing business rules (`R1` through `R11`) inside database triggers backed by `TRG_SUPPORT_PKG` and reusing `REG_UTIL_PKG` and `REPORT_PKG` from Assignment 5, every `INSERT`, `UPDATE`, and `DELETE` is automatically validated, audited, and protected regardless of the client tool used.

### Folder Structure
```text
Assignment6/
├── 01_setup_and_baseline.sql       -- Phase 0: ENROLLMENT_AUDIT table, sequence, and baseline queries
├── 02_trg_support_pkg.sql          -- Phase 1: Standardized error codes (-20101..-20109) & maintenance mode
├── 03_validation_triggers.sql      -- Phase 2: BEFORE row-level triggers (R1, R2, R3, R5, R6, R9, R11)
├── 04_audit_cascade_triggers.sql   -- Phase 3: AFTER row/statement & BEFORE statement triggers (R4, R7, R8, R10)
├── 05_report_pkg_audit.sql         -- Phase 4: REPORT_PKG extended with explicit/parameterized audit_report
├── 06_go_live_test.sql             -- Phase 5.1: Plain-SQL Go-Live verification suite (G1–G18) + ROLLBACK
├── 07_trigger_management.sql       -- Phase 5.2: DBA trigger inspection, disable/enable test & final checks
├── README.md                       -- Architecture, execution order, Go-Live analysis & README answers
└── 29670_cyuzuzo_lydivine_assignment6.pdf
```

---

## 2. Phase 0 SQL Baseline Counts

Before creating any triggers, the three baseline queries in `01_setup_and_baseline.sql` were executed against the existing `XEPDB1` schema (75 enrollments, 50 students):

| Baseline Check | Rule | Rows Returned | Observation |
| :--- | :---: | :---: | :--- |
| **1. Grade Mismatches** | R5 | **13 rows** | Enrollments `2, 14, 16, 24, 31, 35, 43, 47, 53, 62, 68, 69, 73` had stored letter grades that disagreed with their numeric scores (e.g., `88` stored as `A` instead of `B`, `78.5` stored as `B` instead of `C`). |
| **2. Capacity Check** | R4 | **0 rows** | Empty result set — no course currently exceeded `max_students`. |
| **3. Student Formatting Check** | R1 | **> 0 rows** | Identified existing student records with mixed-case e-mails or unformatted names prior to trigger activation. |

---

## 3. How the Triggers Work Together & Firing Order on `INSERT` into `ENROLLMENTS`

All 8 triggers cooperate with `TRG_SUPPORT_PKG` (for uniform `ORA-20101` to `ORA-20109` error formatting and the private `g_maintenance_mode` flag) and `REG_UTIL_PKG` (for `round_score`, `letter_grade`, and `student_name`).

When a plain SQL `INSERT INTO enrollments ...` statement executes, Oracle fires the `ENROLLMENTS` triggers in strict **timing and level order**:

1. **`trg_enrollments_maintenance` (`BEFORE STATEMENT` — Rule R10):**
   * Fires **once** before any row is touched. If `trg_support_pkg.is_maintenance_mode` is `TRUE`, it immediately aborts the statement with `-20108` (`System is in maintenance mode`).
2. **Row-Level `BEFORE INSERT` Triggers (for each inserted row):**
   * **`trg_enrollments_before_insert` (`BEFORE EACH ROW` — Rules R2, R3, R11):**
     * Populates missing `enrollment_date` (`SYSDATE`) and `status` (`'Active'`).
     * Queries `STUDENTS` to confirm `status = 'Active'` (otherwise raises `-20102`) and checks `COURSES` so 500-level courses (`CS501`) reject students with `GPA < 3.0` (`-20109`).
   * **`trg_enrollments_score` (`BEFORE EACH ROW` — Rules R5, R6):**
     * Validates that any supplied `score` is between `0` and `100` (otherwise raises `-20104`), rounds `:NEW.score` to the nearest `0.5` via `reg_util_pkg.round_score`, and sets `:NEW.grade` via `reg_util_pkg.letter_grade` (or `NULL` when score is `NULL`).
3. **Row-Level `AFTER INSERT` Trigger (after row constraints succeed):**
   * **`trg_enrollments_audit` (`AFTER EACH ROW` — Rule R7):**
     * Inserts an `'I'` record into `ENROLLMENT_AUDIT` capturing the final defaulted/rounded `:NEW.status`, `:NEW.score`, and `:NEW.grade`, plus `USER` and `SYSTIMESTAMP`.
4. **`trg_enrollments_capacity` (`AFTER STATEMENT` — Rule R4):**
   * Fires **once** after all rows in the statement have been inserted and audited. Aggregates `Active` enrollments per course against `courses.max_students`; if any course exceeds capacity, it raises `-20103` (`Course is full`), rolling back the entire statement (including any audit rows inserted in step 3).

---

## 4. Key Design Decisions

* **Centralized Error & State Package (`TRG_SUPPORT_PKG`):** Declaring all error constants (`-20101` through `-20109`) and routing every `RAISE_APPLICATION_ERROR` call through `trg_support_pkg.raise_error` guarantees consistent message prefixes across all triggers and eliminates hardcoded error literals. Storing `g_maintenance_mode` as a private package body variable initialized to `FALSE` ensures it can only be toggled via `set_maintenance_mode`.
* **Reuse of Assignment 5 Packages:** Rather than duplicating grade boundary logic or rounding formulas inside triggers, `trg_enrollments_score` delegates directly to `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade`, and `report_pkg.audit_report` reuses `reg_util_pkg.student_name` and `reg_constants_pkg`.
* **Cascading Updates (`trg_students_status_cascade`):** Using `WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')` ensures the trigger only runs on genuine deactivation transitions. When it updates `ENROLLMENTS.status` to `'Dropped'`, `trg_enrollments_audit` automatically fires to log the cascaded status change (`U status Active -> Dropped`).
* **Transaction-Safe Go-Live Suite (`06_go_live_test.sql`):** All 18 tests run inside one transaction using dynamic SQL lookups (`ROW_NUMBER()`, `MAX(student_id) + 1`, `RETURNING ... INTO`) and conclude with `report_pkg.audit_report` followed by `ROLLBACK`, leaving the production dataset untouched.

---

## 5. Go-Live Test Results & Variance Analysis (G1–G18)

All 18 Go-Live tests passed (`PASS`):

| Test | Expected Result | Actual Result |
| :---: | :--- | :--- |
| **G1** | 71 rows updated; grade-mismatch query returns 0 rows | **PASS:** Updated **72 rows**; grade mismatches = 0 *(see note below)* |
| **G2** | Stored as `Jane / Doe / jane.doe@email.com / Active` | **PASS:** Stored as `Jane / Doe / jane.doe@email.com / Active` |
| **G3** | `-20101` (invalid student) | **PASS:** `ORA-20101: Invalid student data: Invalid e-mail format: jane.doe-at-email` |
| **G4** | `-20101` (invalid student) | **PASS:** `ORA-20101: Invalid student data: Invalid student status: Expelled` |
| **G5** | Inserted with today's date and status `Active` | **PASS:** Enrollment `76` inserted with date `2026-11-27` and status `Active` |
| **G6** | `-20109` (GPA too low) | **PASS:** `ORA-20109: GPA too low for 500-level course: Student 1016 has GPA 2.86 for CS501 (minimum 3.00 required)` |
| **G7** | 1 enrollment set to `Dropped` | **PASS:** Student `1049` Suspended; `1` enrollment set to `Dropped` (cascaded & audited) |
| **G8** | `-20102` (student not active) | **PASS:** `ORA-20102: Student is not Active: Student 1049 has status Suspended` |
| **G9** | Allowed (3 Active enrollments) | **PASS:** Course `115` (`ENG101`) `max_students` set to `3` (3 Active enrollments) |
| **G10** | `-20103` (course full); insert undone | **PASS:** `ORA-20103: Course is full: ENG101 has 4 of 3 seats taken` |
| **G11** | `-20107` (capacity too low) | **PASS:** `ORA-20107: Course capacity too low: ENG101 currently has 3 Active enrollment(s); cannot set max_students to 2` |
| **G12** | Stored as `87.5`, grade `B` | **PASS:** Enrollment `76` stored as `score=87.5, grade=B` |
| **G13** | `-20104` (invalid score) | **PASS:** `ORA-20104: Invalid score: Score 105 must be between 0 and 100` |
| **G14** | `-20105` (grade change) | **PASS:** `ORA-20105: Direct grade change not allowed: Cannot update grade directly without updating score` |
| **G15** | `-20106` (course in use) | **PASS:** `ORA-20106: Course is in use: CS101 still has 10 enrollment(s)` |
| **G16** | `-20108` (maintenance mode) | **PASS:** `ORA-20108: System is in maintenance mode: ENROLLMENTS table is locked for maintenance` |
| **G17** | `I = 1, U = 73, D = 0` | **PASS:** Audit counts -> `I=1, U=74, D=0` *(see note below)* |
| **G18** | 75 enrollments, 50 students, course 115 back to 35 seats, no audit rows | **PASS:** After `ROLLBACK` -> `75` enrollments, `50` students, course `115` `max_students=35`, audit rows=`0` |

### Explanation of Expected vs. Actual Count Difference (G1 & G17)
* In **G1**, `UPDATE enrollments SET score = score WHERE score IS NOT NULL` updated **72 rows** instead of 71 because the `ENROLLMENTS` table in our `XEPDB1` lab database contained **72 graded enrollments** (out of 75 total rows, with 3 ungraded).
* Consequently, in **G17**, the total update audit count was **74** (`72` score recalculations from G1 + `1` cascaded status update to `'Dropped'` from G7 + `1` score update to `87.5` from G12 = `74`), alongside `1` insert (G5) and `0` deletes.

---

## 6. Answers to Required README Questions (Phases 3 & 5)

### README Question 1 (Phase 3.3 — Mutating Table Error `ORA-04091` on Rule R4)
> **Question:** First try to put the capacity check of rule R4 inside `trg_enrollments_before_insert`, and test it with an `INSERT ... SELECT` statement. Include a screenshot of the error you get, explain what it means, and explain why the statement-level trigger solves the problem.

* **What the Error Means (`ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`):**  
  When a row-level trigger (`FOR EACH ROW`) on `ENROLLMENTS` queries `ENROLLMENTS` (`SELECT COUNT(*) FROM enrollments WHERE course_id = :NEW.course_id ...`) while a multi-row `INSERT ... SELECT` statement is actively modifying that same table, Oracle blocks the query with `ORA-04091`. Because row-level triggers fire mid-statement while rows are still being inserted one by one, the table is in an inconsistent ("mutating") state—the query result would depend on the arbitrary order in which Oracle processes the rows.
* **Why the Statement-Level Trigger (`trg_enrollments_capacity`) Solves the Problem:**  
  An `AFTER INSERT OR UPDATE OF status` **statement-level** trigger (without `FOR EACH ROW`) fires only **after** the entire DML statement has finished modifying all affected rows in `ENROLLMENTS`. At that point, the table is no longer mutating and is completely consistent, so `trg_enrollments_capacity` can safely run `GROUP BY` and `HAVING COUNT(e.enrollment_id) > c.max_students` across `ENROLLMENTS` and raise `-20103` to roll back the entire statement if any course exceeded capacity.

---

### README Question 2 (Phase 5.2 — `ALTER TRIGGER` as DDL & Transaction Control)
> **Question:** `ALTER TRIGGER` is a DDL statement. Explain what that means for any uncommitted changes in your session, and why trigger management is therefore kept out of the Go-Live test script.

* **Implicit `COMMIT` Behavior of DDL:**  
  In Oracle, every DDL statement (`CREATE`, `ALTER`, `DROP`, `TRUNCATE`) issues an **implicit `COMMIT` both immediately before and immediately after** executing. Therefore, running `ALTER TRIGGER ... DISABLE` or `ALTER TRIGGER ... ENABLE` automatically commits any uncommitted DML transactions in the current session.
* **Why Trigger Management Is Kept Out of `06_go_live_test.sql`:**  
  The Go-Live test script (`06_go_live_test.sql`) relies on running all 18 tests inside a single uncommitted transaction and executing `ROLLBACK` in `G18` to restore the database to its exact initial state (75 enrollments, 50 students, course 115 at 35 seats, 0 audit rows). If `ALTER TRIGGER` were placed inside `06_go_live_test.sql`, its implicit `COMMIT` would permanently save the test data (`Jane Doe`, enrollment `76`, suspended student `1049`, and all audit rows), making `ROLLBACK` ineffective.

---

### README Question 3 (Phase 5.2 — Redundant Checks in Assignment 5's `REGISTRAR_PKG`)
> **Question:** Now that the triggers enforce rules R3, R4 and R11, which checks inside your Assignment 5 `registrar_pkg` have become redundant? Explain whether you would remove them or keep them, and why.

* **Which Checks in `REGISTRAR_PKG` Are Now Redundant:**
  1. **Rule R3 (Active Student Check):** Checking `v_student_status <> reg_constants_pkg.c_student_status_active` inside `registrar_pkg.enroll_student` is now enforced by `trg_enrollments_before_insert` (`-20102`).
  2. **Rule R4 (Course Seat Capacity Check):** Checking `reg_util_pkg.seats_left(p_course_id) <= 0` inside `registrar_pkg.enroll_student` is now enforced at statement completion by `trg_enrollments_capacity` (`-20103`).
  3. **Rule R11 (500-Level Course Minimum GPA Check):** Checking `REGEXP_LIKE(v_course_code, '5[0-9]{2}$') AND v_student_gpa < reg_constants_pkg.c_500_level_min_gpa` inside `registrar_pkg.enroll_student` is now enforced by `trg_enrollments_before_insert` (`-20109`).
  *(In addition, score boundary validation `0..100`, `0.5` rounding, and grade derivation in `record_score` are now guaranteed by `trg_enrollments_score`.)*
* **Whether to Keep or Remove Them — Keep Them (Defense in Depth):**  
  I would **keep** those checks in `registrar_pkg` for three practical engineering reasons:
  1. **Graceful Application-Level Handling & Custom Audit Logging:** `registrar_pkg.enroll_student` catches rejections cleanly, increments its private session rejection counter (`g_rejections_count`), writes descriptive rejection entries to `REGISTRAR_LOG` via `pr_log_action`, and returns a friendly `OUT p_message` string instead of throwing an unhandled exception to the caller.
  2. **Fail-Fast Performance:** Validating preconditions in PL/SQL before issuing `INSERT` avoids unnecessary undo/redo generation and trigger firing overhead when an enrollment is obviously invalid.
  3. **Defense in Depth:** Keeping application-layer validation in `registrar_pkg` alongside database-layer enforcement in triggers ensures that if a trigger is ever temporarily disabled during DBA maintenance, the application API still protects data integrity.

---

## 7. Lessons Learned & Challenges Faced

* **Mutating-Table Avoidance (`ORA-04091`):** Implementing rule `R4` as an `AFTER STATEMENT` trigger (`trg_enrollments_capacity`) rather than a `BEFORE EACH ROW` trigger cleanly solved multi-row `INSERT ... SELECT` validation without causing mutating-table errors.
* **Trigger Interaction & Cascading Execution:** Observing `G7` (`UPDATE students SET status = 'Suspended'`) demonstrated how a row-level trigger on `STUDENTS` (`trg_students_status_cascade`) seamlessly triggers row-level `UPDATE` and audit triggers (`trg_enrollments_audit`) on `ENROLLMENTS` within the same atomic transaction.
* **DDL Side Effects on Transactions:** Separating `07_trigger_management.sql` from `06_go_live_test.sql` reinforced how Oracle DDL statements implicitly commit pending DML transactions.
* **Dynamic ID Resolution in Test Scripts:** Using SQL queries (`ROW_NUMBER()`, `MAX(...) + 1`, `RETURNING ... INTO`) rather than hardcoded primary keys ensured `06_go_live_test.sql` works reliably across repeated runs and different lab database states.
