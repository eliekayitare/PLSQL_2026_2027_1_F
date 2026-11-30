# INSY 8311 - Assignment 5: Registrar Module 2.0 (Packages)

* **Student Name:** Tuyumvire Elissa
* **Student ID:** 29736
* **Course:** INSY 8311 - Database Development with PL/SQL
* **Branch:** `29736_elissa_tuyumvire_assignment5`

---

## 1. Project Files and Run Order

The scripts inside the `Assignment5` folder run in exact numerical order on the `LECTURER` schema (`XEPDB1`):

* `01_setup_and_baseline.sql` - Checks or creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, and runs the baseline SQL queries.
* `02_reg_constants_pkg.sql` - Creates the specification-only package `reg_constants_pkg` holding all fixed rules and constants.
* `03_reg_util_pkg.sql` - Creates `reg_util_pkg` with shared, read-only helper functions and overloaded routines.
* `04_registrar_pkg.sql` - Creates `registrar_pkg` with enrollment, scoring, GPA procedures, private helpers, and session counters.
* `05_report_pkg.sql` - Creates `report_pkg` with tuition functions and cursor-based reports.
* `06_integration_test.sql` - Runs integration tests `P1` through `P15` inside a single transaction and rolls back test changes.
* `07_package_management.sql` - Checks package status, line counts, and dependencies, recompiles `registrar_pkg`, and drops old Assignment 4 standalone routines.

---

## 2. How the Four Packages Depend on Each Other

The packages are built from bottom to top so there are no circular dependencies:

* **`reg_constants_pkg` (Base Level):** Does not depend on any other package. Every other package reads fixed values from here.
* **`reg_util_pkg` (Utility Level):** Depends on `reg_constants_pkg` for grade boundaries (`90, 80, 70, 60`), the `0.5` rounding step, and the `'Active'` status value.
* **`registrar_pkg` (Transaction Level):** Depends on both `reg_constants_pkg` (for validation rules, status, and log action names) and `reg_util_pkg` (for `seats_left`, `student_name`, `round_score`, and `letter_grade`).
* **`report_pkg` (Reporting Level):** Depends on both `reg_constants_pkg` (for the `150,000` RWF tuition rate and `'Active'` status) and `reg_util_pkg` (for `student_name`, `letter_grade`, `seats_left`, and `format_rwf`).

---

## 3. Public and Private Elements (and Why)

### `reg_constants_pkg`
* **Public:** All 18 `CONSTANT` values (`c_grade_a` through `c_act_gpa`) are public so that every package shares one single place for all business rule numbers and text strings.
* **Private:** None (this package has no body).

### `reg_util_pkg`
* **Public:** `letter_grade`, `round_score`, `student_name` (2 overloaded versions), `seats_left` (2 overloaded versions), and `format_rwf`. All of them are read-only functions that can be called inside SQL `SELECT` statements.
* **Private:** None, because every helper function is meant to be shared across packages and SQL queries.

### `registrar_pkg`
* **Public:** `enroll_student` (2 overloaded versions: by `course_id` and by `course_code`), `record_score`, `recalculate_gpa`, `print_session_summary`, and `reset_session`. These are the only actions staff and external programs are allowed to call.
* **Private (Inside Body Only):**
  * **`can_enroll` function:** Kept private so nobody outside the package can call it directly or skip the required validation order (`R1` to `R4`). Test `P14` proved that calling `registrar_pkg.can_enroll` from outside fails with `PLS-00302`.
  * **`log_action` procedure:** Kept private so external users cannot write fake or unverified entries directly into `REGISTRAR_LOG`.
  * **Session variables (`g_enrolled_cnt`, `g_rejected_cnt`, `g_score_saved_cnt`, `g_score_rej_cnt`, `g_gpa_upd_cnt`, `g_session_start`, `g_current_semester`):** Kept private so external scripts cannot manually edit the counters; they only change when real package procedures run or when `reset_session` is called.

### `report_pkg`
* **Public:** `tuition_for_credits`, `tuition_for_student`, `student_transcript`, and `course_report`. These give the Finance Office and Registrar read-only access to billing calculations and formatted reports.
* **Private:** None.

---

## 4. Answers to Assignment Questions

### Question 1 (Phase 1): Why `reg_constants_pkg` has no body, and what would have to be recompiled if the tuition rate changed next year
* **Why there is no body:** `reg_constants_pkg` only declares public `CONSTANT` values in its specification. It has no procedures, no functions, no private variables, and no initialization block, so a package body is not needed.
* **What must be recompiled if the tuition rate changes:** If `c_tuition_per_credit` is updated in `reg_constants_pkg`, `reg_constants_pkg` must be recompiled first, and then the package bodies that depend on it (`report_pkg`, `registrar_pkg`, and `reg_util_pkg`) must be recompiled so they use the new tuition rate.

### Question 2 (Phase 3): When the initialization section runs, and what I observed on a second call vs. a new session
* **When it runs:** The initialization section at the bottom of `registrar_pkg` body runs automatically **once per database session**, the very first time any procedure or element in `registrar_pkg` is called.
* **What I observed:**
  * **First call in the session:** It printed `registrar_pkg loaded for <semester>` and saved the session start time.
  * **Second call in the same session:** It did **not** run the initialization section again and did **not** reprint the loaded message; it kept using the existing session start time and counters.
  * **New session:** Opening a new database connection/session and calling `registrar_pkg` ran the initialization section again and printed a fresh `registrar_pkg loaded...` message.

### Question 3 (Phase 5): Why `print_session_summary` counters did not go back to earlier values after `ROLLBACK`
* **What happened:** When I ran `registrar_pkg.print_session_summary` right after `ROLLBACK` (before calling `reset_session`), the counters still showed `Enrolled: 1, Rejected: 5, Scores saved: 1, Scores rejected: 1, GPA updates: 1`.
* **Why:** `ROLLBACK` only undoes uncommitted changes made to database tables (bringing `ENROLLMENTS` back to 75 rows and removing test rows from `REGISTRAR_LOG`). PL/SQL package variables live in the user session's memory (PGA), not in database tables, so `ROLLBACK` does not reset them. Only `reset_session` or closing the session resets those counters to zero.

### Question 4 (Phase 5): Why changing a package body does not force callers to recompile, while changing its specification can
* **Changing a package body:** External callers and dependent packages only depend on the package **specification** (the public routine names, parameter types, and return types). When you edit and recompile only the body (`ALTER PACKAGE registrar_pkg COMPILE BODY`), the public interface stays the same, so dependent objects remain `VALID`.
* **Changing a package specification:** Editing the specification changes the public contract that other programs depend on, which causes Oracle to mark dependent packages as `INVALID` until they are recompiled.

---

## 5. Challenges Faced and How I Fixed Them

* **Constant Name Mismatch (`PLS-00302` / `ORA-04063`):** When compiling `reg_util_pkg` and `report_pkg`, Oracle gave `PLS-00302` errors on `c_grade_a`, `c_round_step`, and `c_status_active` because an earlier version of `reg_constants_pkg` was still compiled in the database. Re-running `02_reg_constants_pkg.sql` and recompiling the dependent packages in order fixed the issue.
* **Wrong Department Column in `report_pkg` (`ORA-00904`):** My first cursor in `course_report` tried to use `c.department_id`, which gave `ORA-00904: "C"."DEPARTMENT_ID": invalid identifier`. Checking the columns of `COURSES` showed that the column is named `department`, so updating the query to use `c.department` resolved the error.
* **Invalid Leftover Trigger on `STUDENTS` (`ORA-04098`):** Running the setup update in `06_integration_test.sql` failed with `ORA-04098: trigger 'LECTURER.TRG_STUDENT_GPA_AUDIT' is invalid and failed re-validation` from an old lab exercise. Dropping that invalid trigger allowed the integration tests to run smoothly.

---

## 6. Lessons Learned

* Putting all fixed numbers and status strings into `reg_constants_pkg` makes the code cleaner and much easier to update in one place.
* Hiding helper routines like `can_enroll` and `log_action` inside the package body protects business rules from being bypassed by outside scripts.
* Keeping `COMMIT` and `ROLLBACK` outside packaged procedures (`R9`) makes it easy to test full workflows safely and roll everything back without leaving test data in the database.