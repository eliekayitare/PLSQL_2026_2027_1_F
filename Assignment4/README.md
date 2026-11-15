# INSY 8311 – Assignment 4: AUCA Registrar Module

***Student Name:*** Elissa Tuyumvire  
***Student ID:*** 29736  
***Branch:*** `29736_elissa_tuyumvire_assignment4`  
**Database Environment:** Oracle `XEPDB1` (`lecturer` schema) via VS Code Oracle SQL Developer Extension  

---

## 1. Module Organization

The project is organized into five sequential scripts inside the `Assignment4/` directory so that every dependency compiles and executes cleanly from a fresh database state:

1. **`01_setup_and_baseline.sql` (Phase 0):** Creates `REGISTRAR_LOG_SEQ` and the `REGISTRAR_LOG` audit table (with a `CHECK` constraint enforcing valid action types and defaults for `USER` and `SYSDATE`), followed by three read-only SQL baseline queries (course capacity overview, GPA discrepancy check, and ungraded enrollments using `EXISTS`).
2. **`02_functions.sql` (Phase 1):** Implements five read-only helper functions (`fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, and `fn_can_enroll`) with zero DML statements, verified with a `SELECT` query over live table rows.
3. **`03_procedures.sql` (Phase 2):** Implements five core transactional procedures (`pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, and `pr_recalculate_gpa`) that enforce Rules R1–R9 by calling Phase 1 functions and logging every outcome to `REGISTRAR_LOG`.
4. **`04_batch_and_reports.sql` (Phase 3):** Implements `pr_recalculate_all_gpas` (using a cursor `FOR` loop with default and named parameter calls) and `pr_course_report` (using an explicit outer cursor `OPEN`/`FETCH`/`CLOSE` and a parameterized inner cursor with a `CASE` grade counter).
5. **`05_registration_day_test.sql` (Phase 4):** Runs the end-to-end Registration Day simulation (tests T1–T15) inside a single transaction, verifies `REGISTRAR_LOG` counts and `USER_OBJECTS` validity, and ends with `ROLLBACK` to restore the original 75 enrollments and empty log table.

---

## 2. Key Design Decisions

* **Why `fn_can_enroll` returns `VARCHAR2` instead of `BOOLEAN`:**  
  Oracle SQL does not natively support the PL/SQL `BOOLEAN` data type inside SQL queries. If `fn_can_enroll` returned `BOOLEAN` and was called inside a `SELECT` statement, Oracle would raise `ORA-00902: invalid datatype` (or `PLS-00382: expression is of wrong type`). Returning `VARCHAR2` allows `fn_can_enroll` to be tested directly in SQL `SELECT` queries while also communicating the exact first validation rule that failed (`'STUDENT NOT FOUND'`, `'STUDENT NOT ACTIVE'`, `'COURSE NOT FOUND'`, `'ALREADY ENROLLED'`, `'COURSE FULL'`, or `'GPA TOO LOW'`).
* **Caller-Controlled Transactions (Rule R9):**  
  None of the functions or procedures execute `COMMIT` or `ROLLBACK`. Leaving transaction control to the calling script ensures multi-step workflows (such as Phase 4's Registration Day simulation) execute atomically and can be rolled back cleanly after verification.
* **Code Reuse & `%TYPE` Anchoring:**  
  Parameters and local variables are anchored using `%TYPE` (e.g., `students.student_id%TYPE`) to prevent datatype mismatches. Shared logic is centralized rather than duplicated: `fn_can_enroll` calls `fn_seats_left`, `pr_record_score` calls `pr_round_score` and `fn_letter_grade`, `pr_recalculate_gpa` calls `fn_student_average`, and all state-changing procedures log through `pr_log_action`.

---

## 3. Phase 0 vs. Phase 3 GPA Check Comparison

* **Phase 0 SQL Baseline (GPA Check):** Identified **[INSERT_COUNT]** students whose stored `STUDENTS.GPA` differed by more than `0.5` from their Rule R7 calculated GPA.
* **Phase 3 Batch Run (`p_min_graded = 1`, default):** `pr_recalculate_all_gpas` updated **[INSERT_CHANGED_1]** Active students' GPAs and left **[INSERT_UNCHANGED_1]** unchanged.
* **Phase 3 Batch Run (`p_min_graded => 3`, named notation):** `pr_recalculate_all_gpas` updated **[INSERT_CHANGED_3]** Active students' GPAs and left **[INSERT_UNCHANGED_3]** unchanged.
* **Observation:** Phase 3 evaluates every Active student whose stored GPA differs from the recalculated value by even `0.01` (not only differences greater than `0.5`), whereas filtering with `p_min_graded => 3` restricts updates to students with at least three graded courses.

---

## 4. Challenges Faced & Lessons Learned

* **Schema Inspection Before Writing Joins (`pr_course_report`):**  
  Initially, `pr_course_report` failed to compile (`PLS-00905` / `ORA-00904: "C"."DEPARTMENT_ID": invalid identifier`) because I assumed `COURSES` linked to `DEPARTMENTS` and `EMPLOYEES` via foreign keys. Querying `USER_ERRORS` and running `DESC courses` revealed that `DEPARTMENT` and `INSTRUCTOR` are stored directly as `VARCHAR2(50)` columns in `COURSES`. Updating `c_courses` to read those columns directly resolved the error and set all 12 objects to `VALID`.
* **Git Branch Isolation:**  
  Creating a new branch while checked out on a previous assignment branch initially carried older assignment folders into the history. Resetting my branch cleanly onto `29736_elissa_tuyumvire_assignment4` with only the `Assignment4/` directory reinforced the importance of checking `git status` and `git branch` before committing.
* **Single-Transaction Testing:**  
  Running Phase 4 without intermediate commits proved how valuable Rule R9 is: every enrollment, score update, GPA recalculation, and audit log entry executed together and reverted completely upon `ROLLBACK`.