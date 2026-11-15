# Assignment 4 on AUCA Registrar Module

* **Student Name:** INEZA ANGE PROMISE
* **Student ID:** 29803
* **Course:** INSY 8311 – Database Development with PL/SQL
* **Institution:** Adventist University of Central Africa (AUCA)
* **Database Environment:** Oracle Database (`XEPDB1`)
* **Git Branch:** `29803_ineza_ange_promise_assignment4`

---

## 1. Project Overview

The **AUCA Registrar Module** replaces error-prone manual `INSERT` and `UPDATE` statements on core university tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`) with a PL/SQL API inside `XEPDB1`. Previously, manual edits allowed duplicate enrollments, over-capacity courses, out-of-range grades, and unlogged GPA changes.This module encapsulates all validation, grade rounding, GPA recalculation, batch reporting, and audit logging into standalone stored functions and procedures that enforce university rules **R1 through R9** on every call.

---

## 2. Folder & File Organization

All project deliverables live inside the dedicated `Assignment4` directory on branch `29803_ineza_ange_promise_assignment4` and are structured to execute sequentially from file `01` to file `05` on a freshly installed lab database:

```text
Assignment4
├── 01_setup_and_baseline.sql  # Phase 0: REGISTRAR_LOG table, sequence, and 3 SQL baseline queries
├── 02_functions.sql    # Phase 1: 5 standalone read-only helper functions + SQL verification query
├── 03_procedures.sql   # Phase 2: 5 transactional procedures + rounding unit test block
├── 04_batch_and_reports.sql # Phase 3: Batch GPA recalculation & nested cursor department report
├── 05_registration_day_test.sql # Phase 4: End-to-end Registration Day simulation (single transaction and ROLLBACK)
├── README.md    # Documentation, design decisions, lessons learned & conclusion
└── 29803_ineza_ange_promise_assignment4.pdf  # Final project report with code, SQL Developer screenshots & T1–T15 results
```

---

## 3. Business Rules & Object Mapping (R1–R9)

### Rule  University Policy Requirement  Enforcing Object(s) 
 **R1** Only students whose status is `'Active'` may enroll in a course.`fn_can_enroll`, `pr_enroll_student` 
 **R2** A student cannot be enrolled twice in the same course.  `fn_can_enroll`, `pr_enroll_student` 
 **R3** Active enrollments in a course may not exceed `max_students`. `fn_seats_left`, `fn_can_enroll`
 **R4** 500-level courses (first digit of course number is `5`, e.g., `CS501`) require GPA $\ge 3.0$. `fn_can_enroll` 
 **R5**  Scores must be between `0` and `100` and rounded to the nearest `0.5` before storage.`pr_round_score`, `pr_record_score` 
 **R6** Letter grades: $\ge 90$ `A`, $80\text{–}<90$ `B`, $70\text{–}<80$ `C`, $60\text{–}<70$ `D`, $<60$ `F`.  `fn_letter_grade`, `pr_record_score` 
 **R7**  $\text{GPA} = \text{average graded score} / 25$, rounded to 2 decimals, capped at `4.00` (only when $\ge 1$ graded course exists).`fn_student_average`, `pr_recalculate_gpa` 
 **R8**  Every enrollment, rejected enrollment, score change, score rejection, and GPA change is logged with `USER` and `SYSDATE`.  `pr_log_action`, `REGISTRAR_LOG` 
**R9** Functions and procedures **must not** contain `COMMIT` or `ROLLBACK`; the caller controls transaction boundaries. All module functions & procedures 

---

## 4. Module Components Summary

### Phase 0: Setup & SQL Baseline (`01_setup_and_baseline.sql`)
* **`REGISTRAR_LOG` & `REGISTRAR_LOG_SEQ`:** Audit table with a `CHECK` constraint permitting only `'ENROLL'`, `'ENROLL_REJECTED'`, `'SCORE'`, `'SCORE_REJECTED'`, and `'GPA_UPDATE'`, defaulting `logged_by` to `USER` and `logged_at` to `SYSDATE`.
* **Baseline Queries:** Captures pre-module snapshots for (1) course capacity & fill rate (`LEFT JOIN`), (2) stored vs. Rule R7 calculated GPA discrepancies $> 0.5$, and (3) students waiting for grades (`EXISTS` subquery).

### Phase 1: Helper Functions (`02_functions.sql`)
* **`fn_letter_grade(p_score)`:** Converts numeric score to `'A'`–`'F'`, returning `NULL` if `p_score` is `NULL`.
* **`fn_student_name(p_student_id)`:** Returns `'First Last'`, or `'Unknown student'` on `NO_DATA_FOUND`.
* **`fn_seats_left(p_course_id)`:** Computes `max_students - COUNT(Active enrollments)`, or `NULL` if the course does not exist.
* **`fn_student_average(p_student_id)`:** Returns average of graded scores rounded to 2 decimal places, or `NULL` if ungraded.
* **`fn_can_enroll(p_student_id, p_course_id)`:** Evaluates eligibility in strict order: `'STUDENT NOT FOUND'`, `'STUDENT NOT ACTIVE'`, `'COURSE NOT FOUND'`, `'ALREADY ENROLLED'`, `'COURSE FULL'`, `'GPA TOO LOW'`, or `'OK'`.

### Phase 2: Core Procedures (`03_procedures.sql`)
* **`pr_log_action(p_action, p_student_id, p_course_id, p_details)`:** Central logging procedure invoked by all write operations.
* **`pr_round_score(p_score IN OUT)`:** Rounds a numeric score to the nearest `0.5` in place using `ROUND(p_score * 2) / 2`.
* **`pr_enroll_student(p_student_id, p_course_id, p_message OUT)`:** Validates via `fn_can_enroll`; inserts into `ENROLLMENTS` and logs `'ENROLL'`, or logs `'ENROLL_REJECTED'` with the rejection reason.
* **`pr_record_score(p_enrollment_id, p_score, p_message OUT)`:** Enforces `0–100` bounds, rounds via `pr_round_score`, assigns grade via `fn_letter_grade`, checks `SQL%ROWCOUNT`, and logs `'SCORE'` or `'SCORE_REJECTED'`.
* **`pr_recalculate_gpa(p_student_id, p_old_gpa OUT, p_new_gpa OUT)`:** Computes Rule R7 GPA via `fn_student_average`, updates `STUDENTS` only when GPA changes, and logs `'GPA_UPDATE'`.

### Phase 3: Batch Processing & Reports (`04_batch_and_reports.sql`)
* **`pr_recalculate_all_gpas(p_min_graded DEFAULT 1, p_changed OUT, p_unchanged OUT)`:** Iterates over Active students meeting the graded-course threshold using a cursor `FOR` loop, calls `pr_recalculate_gpa`, and tallies updated vs. unchanged GPAs.
* **`pr_course_report(p_department DEFAULT NULL)`:** Uses an explicit outer cursor (`OPEN`, `FETCH`, `CLOSE`) over department courses and a parameterized inner cursor over Active enrollments, computing per-course averages, remaining seats (`fn_seats_left`), and `A–F` grade distributions via `CASE`.

### Phase 4: Integration Test (`05_registration_day_test.sql`)
* Simulates a complete Registration Day workflow (test cases **T1–T15**) inside a single transaction—testing valid/rejected enrollments, score rounding/rejections, GPA updates, department reporting, and `USER_OBJECTS` validity—before executing `ROLLBACK` to restore the exact 75-row baseline state.

---

## 5. Key Design Decisions

1. **Why `fn_can_enroll` Returns `VARCHAR2` Instead of `BOOLEAN`:**
   * **SQL Compatibility:** In Oracle SQL (prior to Oracle 23ai native SQL boolean support in all contexts), `BOOLEAN` is a PL/SQL-only data type and is invalid inside SQL queries. Attempting to execute `SELECT fn_can_enroll(1010, 103) FROM dual;` on a `BOOLEAN` function raises **`ORA-00902: invalid datatype`** (or `ORA-06552`). Returning `VARCHAR2` allows `fn_can_enroll` to run directly inside SQL `SELECT` statements.
   * **Rich Diagnostic Feedback:** A boolean only conveys `TRUE` or `FALSE`, whereas returning `'OK'` or the exact rule failure string (`'COURSE FULL'`, `'GPA TOO LOW'`, etc.) lets `pr_enroll_student` report and log the precise reason immediately without extra queries.
2. **Side-Effect-Free Functions:**
   * None of the five functions perform `INSERT`, `UPDATE`, or `DELETE`, guaranteeing they can be invoked safely inside SQL queries without triggering `ORA-14551: cannot perform a DML operation inside a query`.
3. **Caller-Managed Transactions (`Rule R9`):**
   * Omitting `COMMIT` and `ROLLBACK` inside all stored procedures keeps each procedure composable within larger transactions, enabling `05_registration_day_test.sql` to execute 15 integration checks atomically and revert everything cleanly via `ROLLBACK`.
4. **Object Reuse & `%TYPE` Anchoring:**
   * Procedures delegate shared rules to existing functions/procedures (`fn_seats_left`, `pr_round_score`, `fn_letter_grade`, `fn_student_average`, `pr_log_action`), and all column-bound parameters/variables use `%TYPE` to prevent breakage if column sizes change.

---

## 6. Phase 0 vs. Phase 3 Comparison (GPA Reconciliation)

* **Phase 0 (`01_setup_and_baseline.sql` – Query 2):** Identified Active/enrolled students whose stored `STUDENTS.GPA` differed from the Rule R7 formula by **more than `0.5`**.
* **Phase 3 (`pr_recalculate_all_gpas`):**
  * **Default call (`p_min_graded => 1`):** Evaluates every Active student with at least 1 graded course. Every student flagged in Phase 0 Query 2 (plus any Active student whose stored GPA differed by $\le 0.5$) is updated and counted in `p_changed`, while Active students whose stored GPA already matched Rule R7 are counted in `p_unchanged`.
  * **Named call (`p_min_graded => 3`):** Narrows batch recalculation to Active students with at least 3 graded courses, leaving students with 1 or 2 graded courses untouched and demonstrating how parameter thresholds filter batch scope.

---

## 7. How to Execute in SQL Developer

1. Open **Oracle SQL Developer** and connect to **`XEPDB1`** using your project schema.
2. Enable DBMS output in your SQL Worksheet:
   ```sql
   SET SERVEROUTPUT ON SIZE UNLIMITED;
   ```
3. Run each script in strict numerical order (`01` through `05`) using **F5 (Run Script)**:
   ```sql
   @Assignment4 01_setup_and_baseline.sql
   @Assignment4 02_functions.sql
   @Assignment4 03_procedures.sql
   @Assignment4 04_batch_and_reports.sql
   @Assignment4 05_registration_day_test.sql
   ```

---

## 8. Lessons Learned & Challenges Faced

* **Validation Ordering in `fn_can_enroll`:** Verifying student existence and `'Active'` status before querying course capacity or GPA avoids `NO_DATA_FOUND` errors on invalid IDs and guarantees deterministic error messages.
* **Half-Point Score Rounding (`Rule R5`):** Standard `ROUND(score, 1)` rounds to tenths; multiplying by 2 before rounding and dividing by 2 (`ROUND(p_score * 2) / 2`) cleanly enforces nearest-`0.5` rounding (`87.3 -> 87.5`, `91.2 -> 91.0`).
* **Course Level Extraction (`Rule R4`):** Using `REGEXP_LIKE(v_course_code, '^[A-Za-z]+5[0-9]*')` accurately identifies 500-level courses regardless of department prefix length (e.g., `CS501` vs. `MATH502`).
* **Cursor Nesting & `SQL%ROWCOUNT`:** Combining an explicit outer cursor with a parameterized inner cursor in `pr_course_report` simplified department grade breakdowns, while checking `SQL%ROWCOUNT = 0` in `pr_record_score` ensured non-existent enrollment IDs were caught and logged cleanly.

---

## 9. Conclusion

The **AUCA Registrar Module** successfully replaces ad-hoc manual table updates with a disciplined, rule-enforcing PL/SQL architecture inside `XEPDB1`. Across all five development phases, the standalone functions and procedures enforce every institutional rule (**R1–R9**) at execution time, eliminate duplicated validation logic through modular reuse, and maintain a complete audit trail in `REGISTRAR_LOG`. End-to-end testing via `05_registration_day_test.sql` (**T1–T15**) confirmed accurate rule enforcement, reporting, and clean transaction rollback, providing a verified foundation for encapsulating the module into a PL/SQL package in Assignment 5.