# INSY 8311 - Database Development with PL/SQL
## Project: The AUCA Registrar Module - Procedures and Functions

**Student Name:** Iradukunda Diane  
**Student ID:** 20251SEN123  
**Branch Name:** 20251SEN123_iradukunda_diane_assignment4  
**Academic Institution:** Adventist University of Central Africa (AUCA)  
**Submission Date:** November 2026  

---

## 1. Module Overview & Directory Organization

The AUCA Registrar Module replaces error-prone, manual DML updates previously performed by administrative staff with a centralized, modular layer of stored database subprograms. The module enforces all university academic business rules (R1 through R9), prevents illegal state transitions (such as duplicate enrollments or course over-capacity), and automatically logs every transaction or rejected request into an audit trail table (`REGISTRAR_LOG`).

The project is structured inside the dedicated `Assignment4/` repository directory into five numbered SQL scripts, a verification report, and documentation:

Assignment4/
├── 01_setup_and_baseline.sql       # Phase 0: Log table, sequence, and SQL baseline queries
├── 02_functions.sql                # Phase 1: Pure helper functions and SQL verification
├── 03_procedures.sql               # Phase 2: Core transactional procedures and logging
├── 04_batch_and_reports.sql        # Phase 3: Batch GPA updates and cursor-based reports
├── 05_registration_day_test.sql    # Phase 4: Full integration simulation and verification
├── README.md                       # Architectural design notes, comparisons, and reflections
└── 20251SEN123_iradukunda_diane_assignment4.pdf # Execution screenshots and completed test table

---

## 2. System Architecture & Design Decisions

### 2.1 The Return Type of `fn_can_enroll`: `VARCHAR2` vs. `BOOLEAN`
A core design requirement of Phase 1 was deciding the return type of the enrollment validation function `fn_can_enroll`. In PL/SQL programming, validation routines often use `BOOLEAN` (`TRUE`/`FALSE`). However, `fn_can_enroll` was intentionally designed to return `VARCHAR2`:

1. **SQL Engine Compatibility:**
   In Oracle Database engines prior to version 23ai, the SQL parser does not support the PL/SQL `BOOLEAN` data type. If a function returns a `BOOLEAN`, attempting to call it inside a plain SQL statement (for example, `SELECT fn_can_enroll(student_id, course_id) FROM students`) raises compilation error `ORA-00902: invalid datatype` or `PLS-00382: expression is of wrong type`. Returning a `VARCHAR2` ensures that the function complies with purity requirements and can be queried directly in SQL views, reports, and baseline queries.

2. **Diagnostic Error Propagation:**
   A `BOOLEAN` return value is binary—it can only communicate that an action succeeded (`TRUE`) or failed (`FALSE`). When an enrollment is rejected, administrative staff need to know *why* it failed. Returning a formatted `VARCHAR2` string allows the function to convey `'OK'` upon success or return the exact failure reason (`'STUDENT NOT FOUND'`, `'STUDENT NOT ACTIVE'`, `'COURSE NOT FOUND'`, `'ALREADY ENROLLED'`, `'COURSE FULL'`, or `'GPA TOO LOW'`). This string is passed directly into `pr_enroll_student` to populate the `details` column of `REGISTRAR_LOG` and display user-friendly output messages.

### 2.2 Strict Transaction Boundaries (Rule R9)
In compliance with Rule R9, neither `COMMIT` nor `ROLLBACK` is placed inside any standalone stored procedure or function in Phases 1 through 3. 
* Functions and procedures serve as reusable domain building blocks. If an internal subprogram commits, it strips the calling environment of transaction atomicity, making rollback of composite operations impossible.
* The transaction boundary is reserved exclusively for the client-facing calling script (`05_registration_day_test.sql`), ensuring that all batch steps execute in a single isolated transaction and roll back cleanly without leaving residual test data.

### 2.3 Modular Code Reuse
To satisfy the grading ground rules and eliminate duplicated code:
* `fn_can_enroll` reuses `fn_seats_left` to evaluate course capacity (Rule R3).
* `pr_enroll_student` calls `fn_can_enroll` for validation and `fn_student_name` for output message construction.
* `pr_record_score` delegates rounding logic directly to `pr_round_score` and grade translation to `fn_letter_grade`.
* `pr_recalculate_gpa` computes averages via `fn_student_average`.
* `pr_recalculate_all_gpas` iterates active students and delegates actual student calculations to `pr_recalculate_gpa`.
* `pr_course_report` calls `fn_seats_left` inside its explicit cursor loop.
* All logging across every procedure is routed through `pr_log_action`.

---

## 3. Phase 0 Baseline vs. Phase 3 Recalculation Analysis

During the Phase 0 baseline check (`01_setup_and_baseline.sql`, Query 2), the database was audited for students whose stored GPA in `STUDENTS` differed by more than 0.5 from their true score average calculated under Rule R7:

Calculated GPA = LEAST(ROUND(AVG(score) / 25, 2), 4.00)

### Observations & Numerical Comparison:
1. **Baseline Discrepancy (Phase 0):**
   * Multiple students in the initial seed data had discrepancies exceeding 0.5 between their stored `gpa` column and their completed enrollments. For instance, student 1001 had an initial stored GPA of 3.80, whereas their true average graded score gave 3.57. Similarly, student 1010 had an initial GPA of 2.80, which diverged from their actual graded performance.
   * Query 3 identified several students with ungraded enrollments (`score IS NULL`), confirming that Rule R7 must only take effect when a student possesses graded courses.

2. **Batch Processing Behavior (Phase 3):**
   * Running `pr_recalculate_all_gpas` with the default threshold (`p_min_graded => 1`) processed every active student with at least 1 graded course. This updated all divergent GPAs, aligning the `STUDENTS.gpa` column with `REGISTRAR_LOG` audit records (`GPA_UPDATE`).
   * When calling `pr_recalculate_all_gpas(p_min_graded => 3)`, the number of updated records decreased noticeably. Students with only 1 or 2 completed graded courses were bypassed by the cursor filter, leaving their GPAs untouched. This proves that parameterizing the batch procedure successfully prevents premature GPA adjustments for freshmen or students with incomplete course loads.

---

## 4. Lessons Learned

* **Subprogram Purity & Side Effects:** Writing functions callable from SQL queries requires strict adherence to purity rules: no DML modifications, no transaction commands (`COMMIT`/`ROLLBACK`), and disciplined exception handling so queries do not fail on missing keys.
* **IN OUT Parameter Mechanics:** Working with `pr_round_score(p_score IN OUT NUMBER)` demonstrated how `IN OUT` parameters allow in-place value modification, enabling compact utility routines without requiring return statement allocations.
* **Explicit vs. Parameterized Cursor Design:** Constructing `pr_course_report` highlighted the architectural difference between managing an explicit cursor manually (`OPEN`, `FETCH`, `CLOSE`) for top-level entities versus using a parameterized cursor loop (`c_enrollments(cp_course_id)`) to fetch child records dynamically.
* **Defensive Exception Handling:** Implementing `NO_DATA_FOUND` handlers in `fn_student_name` and `fn_seats_left` showed how functions can degrade gracefully (returning `'Unknown student'` or `NULL`) instead of halting batch processes.

---

## 5. Challenges Faced & Solutions

1. **Precision Rounding to 0.5 (Rule R5):**
   * *Problem:* Standard SQL `ROUND(val)` only rounds to integer or decimal places, not half-units (0.5).
   * *Solution:* Implemented the arithmetic transformation `ROUND(p_score * 2) / 2`. Multiplying by 2 maps values like 87.3 to 174.6, which rounds to 175; dividing by 2 yields exactly 87.5.
2. **Detecting 500-Level Courses (Rule R4):**
   * *Problem:* Course codes are alphanumeric strings of varying prefixes and lengths (e.g., `CS501`, `MATH505`).
   * *Solution:* Extracted the numeric component using regular expression pattern matching `REGEXP_SUBSTR(course_code, '[0-9]+')` and verified that the leading digit was `'5'`.
3. **Implicit Cursor Evaluation via `SQL%ROWCOUNT`:**
   * *Problem:* In `pr_record_score`, updating a nonexistent enrollment ID does not trigger a `NO_DATA_FOUND` exception because `UPDATE` statements simply update zero rows without raising an error.
   * *Solution:* Checked `IF SQL%ROWCOUNT = 0 THEN` immediately after the `UPDATE` statement to capture missing enrollment IDs, write `SCORE_REJECTED` to the log, and set the rejection message.
4. **Autonomous Testing with Clean Rollback:**
   * *Problem:* Running integration tests that insert and update data tends to dirty the lab schema, causing subsequent runs to fail on unique constraints (Rule R2).
   * *Solution:* Enclosed all 7 test steps in `05_registration_day_test.sql` within a single uncommitted transaction, terminating with `ROLLBACK;`. Verification queries confirmed that `ENROLLMENTS` remained at 75 rows and `REGISTRAR_LOG` had 0 residual test entries.