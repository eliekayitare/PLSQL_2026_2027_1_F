# INSY 8311 — Assignment 5

**Student:** IRIBAGIZA Benitha Laura  
**Student ID:** 29594  
**Course:** INSY 8311 — Database Development with PL/SQL  
**Database Environment:** Oracle `XEPDB1`  
**Folder:** `Assignment5/`  

---

## 1. Project Overview & Architecture

In Assignment 5, the standalone procedures and functions from Assignment 4 were organized into four modular PL/SQL packages working on `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, `DEPARTMENTS`, and `REGISTRAR_LOG`:

* **`01_setup_and_baseline.sql` (Phase 0):** This phase was all about setting up `REGISTRAR_LOG` and its sequence only if missing and keeping existing data if already present and runs baseline checks on enrollments, tuition, and course grades.
* **`02_reg_constants_pkg.sql` (Phase 1):** In this phase I created a specification only package holding shared constants (`c_*`) for statuses, grade thresholds, score limits, GPA rules, tuition rate, and log action names so rules are not hardcoded in different places.
* **`03_reg_util_pkg.sql` (Phase 2):** Here I created utility functions (`student_name`, `round_score`, `letter_grade`, `seats_left`, `format_rwf`) with overloaded versions and a SQL proof query.
* **`04_registrar_pkg.sql` (Phase 3):** This has registrar operations (`enroll_student` overloaded by course ID and course code, `record_score`, `recalculate_gpa`, `print_session_summary`, and `reset_session`), private helper routines (`can_enroll` and `log_action`), session state variables, and a session initialization block.
* **`05_report_pkg.sql` (Phase 4):** I did tuition calculations (`tuition_for_credits` and `tuition_for_student`) and reporting procedures (`student_transcript` using a cursor `FOR` loop, and `course_report` using explicit outer and parameterized inner cursors).
* **`06_integration_test.sql` (Phase 5.1):** A test of (`P1`–`P15`) inside a single transaction ending with `ROLLBACK` to restore database state.
* **`07_package_management.sql` (Phase 5.2):** Package inspection (`USER_OBJECTS`, `USER_SOURCE`, `USER_DEPENDENCIES`), recompiling `REGISTRAR_PKG` body (`ALTER PACKAGE registrar_pkg COMPILE BODY`), and dropping retired standalone `PR_*` procedures after checking dependencies[cite: 4].

### Package Dependency Flow
* `reg_constants_pkg` has no package it depends on and provides shared constants to the other packages which are`reg_util_pkg`, `registrar_pkg`, and `report_pkg`.
* `reg_util_pkg` gives helper functions that can be reused for example(`student_name`, `round_score`, `letter_grade`, `seats_left`, `format_rwf`) to `registrar_pkg` and `report_pkg`.
* `registrar_pkg` enforces business rules and logs actions to `REGISTRAR_LOG` without issuing `COMMIT` or `ROLLBACK`.
* `report_pkg` calculates tuition and prints formatted transcript and course reports using cursors.

---

## 2. Public vs. Private Design Decisions

* **Public interface vs. private helpers:** Only the routines external callers should use are declared in each package specification. Internal helpers like `can_enroll` and `log_action` are placed only in `registrar_pkg` body so outside callers cannot pass enrollment checks or misuse internal logging .
* **Overloading without duplication:**
  * `reg_util_pkg.student_name` works either with `p_student_id` or with `(p_first_name, p_last_name)`.
  * `reg_util_pkg.seats_left` works either with `p_course_id` or with `p_course_code`, with the code looking up the ID and calling the ID version.
  * `registrar_pkg.enroll_student` works either with `(p_student_id, p_course_id, p_message)` or with `(p_student_id, p_course_code, p_message)`, assigning to the ID version so enrollment rules and logging stay in one place.
  * Two single-`NUMBER` versions of `seats_left` would not work because Oracle could not tell from a single `NUMBER` argument whether you passed a `course_id` or something else with the same type.
* **No `COMMIT` or `ROLLBACK` inside packages:** Keeping transaction control outside the packages lets callers run multi-step operations and roll back test runs cleanly.

---

## 3. Answers to Assignment Questions

### Question 1 — Reason of using a specification only constants package (`reg_constants_pkg`)
Putting constants in `reg_constants_pkg` gives every package and script a single source of truth for rules like passing/grade cutoffs, score range (`0` to `100`), GPA cap (`4.00`), tuition per credit, and log action labels. If a rule changes later, it only needs to be updated in one place instead of going through every procedure and function.

### Question 2 — How package initialization works across calls and sessions
* **When it runs:** The initialization block runs once when a package is first loaded into a session's state.
* **Second call in the same session:** Calling `registrar_pkg` again in the same session does not re-run the initialization block. It keeps the existing session start time and preserves in-memory counter values until `reset_session` is called or the session ends.
* **First call in a new session:** Opening a new session loads the package fresh for that session, so the initialization block runs again (`registrar_pkg loaded for ...`), sets a new session start time, and starts counters at `0`.

### Question 3 — Why `ROLLBACK` undoes table changes but not package session variables
`ROLLBACK` only undoes uncommitted SQL data changes (`INSERT`, `UPDATE`, `DELETE`) on database tables (`ENROLLMENTS`, `STUDENTS`, `COURSES`, `REGISTRAR_LOG`). Package variables (`g_enrolled_count`, `g_rejected_count`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates`) live in PL/SQL session memory rather than transactional table rows, so `ROLLBACK` does not reset them use `registrar_pkg.reset_session` to reset counters back to `0`.

### Question 4 — Comparison between package specification and package body changes and dependencies
Changing a package body does not force dependent objects to recompile because the public interface in the package specification stays the same. As long as the new body compiles cleanly, existing callers keep working without invalidation.

Changing a package specification can invalidate dependent objects because public declarations (such as names, parameters, types, or constants) that other units depend on may change, requiring dependent objects to be recompiled or revalidated.

---

## 4. Testing, Challenges & Lessons Learned

* **Testing summary:** I verified all four packages (`REG_CONSTANTS_PKG`, `REG_UTIL_PKG`, `REGISTRAR_PKG`, `REPORT_PKG`) are `VALID` in `USER_OBJECTS`, confirmed private `can_enroll` is blocked outside `registrar_pkg`, tested session initialization across two sessions, ran `P1`–`P15` in `06_integration_test.sql` with `ROLLBACK` (confirming `ENROLLMENTS` returned to 75 rows and test log rows were removed), and retired the old standalone `PR_*` procedures in `07_package_management.sql`.
* **Challenges & practical fixes:**
  * Referencing a PL/SQL package constant directly inside a SQL `SELECT` list raised `ORA-06553` / `PLS-221`, so SQL proof queries passed numeric values into PL/SQL functions instead.
  
* **Key lessons learned:** Grouping related logic into packages improves organization, encapsulation, and reuse; checking `USER_OBJECTS` and `USER_DEPENDENCIES` prevents broken references when recompiling or dropping objects; and keeping test scripts inside a single `ROLLBACK` block makes repeated testing safe and clean.