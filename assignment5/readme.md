
## 1. Assignment Overview

This assignment refactors the standalone functions and procedures from Assignment 4 into a modular, four-package Oracle PL/SQL architecture (**Registrar Module 2.0**). By grouping related routines, centralizing fixed business constants, hiding internal validation and audit helpers, and tracking session-level activity counters, the module enforces all business rules (`R1`-`R10`) cleanly and safely for both academic administration and Finance Office tuition reporting.

### Repository & Script Structure

```text
Assignment5/
 01_setup_and_baseline.sql     # Phase 0: Log table/sequence check & SQL baseline queries
02_reg_constants_pkg.sql      # Phase 1: Centralized business constants (specification only)
03_reg_util_pkg.sql           # Phase 2: Read-only utility functions & overloading
04_registrar_pkg.sql          # Phase 3: Core enrollment, scoring, GPA & session state
05_report_pkg.sql             # Phase 4: Tuition functions, student transcript & course report
06_integration_test.sql       # Phase 5.1: End-to-end transactional tests (P1-P15) & ROLLBACK
07_package_management.sql     # Phase 5.2: DBA status/dependency checks & cleanup of old objects
README.md                     # Documentation, architecture & README question answers 28877_umuhire_kevine_assignment5.pdf
```

---

## 2. Package Architecture & Dependencies

The four packages follow a layered dependency hierarchy confirmed via `USER_DEPENDENCIES`:

```text
                 
   reg_constants_pkg   (Specification only zero dependencies)
  reg_util_pkg     

registrar_pkg  >>>>  report_pkg  >>>>>  registrar_pkg >>>>>  report_pkg 
                

```

1. **`reg_constants_pkg` (Foundation Layer):** Contains only `CONSTANT` declarations. It depends on no other custom package.
2. **`reg_util_pkg` (Utility Layer):** Depends on `reg_constants_pkg` for grade thresholds (`c_grade_*`), rounding step (`c_score_step`), and active status (`c_status_active`). Its overloaded `seats_left(VARCHAR2)` also calls `seats_left(NUMBER)` internally.
3. **`registrar_pkg` (Transaction Layer):** Depends on `reg_constants_pkg` (validation thresholds, score bounds, GPA divisor/cap, log action codes) and `reg_util_pkg` (`seats_left`, `student_name`, `round_score`, `letter_grade`).
4. **`report_pkg` (Reporting Layer):** Depends on `reg_constants_pkg` (`c_tuition_per_credit`, `c_status_active`) and `reg_util_pkg` (`format_rwf`, `seats_left`, `letter_grade`).

---

## 3. Public vs. Private Elements & Design Justifications

### `reg_constants_pkg`
* **Public:** All business rule constants (`c_grade_a_min` through `c_act_gpa_update`).
* **Private:** None (specification-only package).
* **Justification:** Exposing constants in a single specification eliminates magic numbers (`25`, `150000`, `'Active'`) across SQL and PL/SQL routines.

### `reg_util_pkg`
* **Public:** `letter_grade`, `round_score`, `student_name` (2 overloads), `seats_left` (2 overloads), and `format_rwf`.
* **Private:** None.
* **Justification:** Every routine is a pure, read-only helper designed to be called both by other packages (`registrar_pkg`, `report_pkg`) and directly inside SQL `SELECT` queries.

### `registrar_pkg`
* **Public:**
  * `enroll_student` (overloaded by `p_course_id` and `p_course_code`)
  * `record_score`
  * `recalculate_gpa`
  * `print_session_summary`
  * `reset_session`
* **Private (Body Only):**
  * `check_enrollment_rules` / `can_enroll`: Validates rules `R1`–`R4` in strict order (`STUDENT NOT FOUND`, `STUDENT NOT ACTIVE`, `COURSE NOT FOUND`, `ALREADY ENROLLED`, `COURSE FULL`, `GPA TOO LOW`). Keeping it private prevents external callers from bypassing validation rules or calling incomplete checks outside an enrollment workflow.
  * `write_audit` / `log_action`: Inserts audit records into `REGISTRAR_LOG` (`R8`). Hiding this procedure prevents arbitrary users or external scripts from inserting forged or unverified audit rows into the log table.
  * Session state variables (`g_boot_time`, `g_active_term`, `g_ok_enroll`, `g_rej_enroll`, `g_ok_scores`, `g_rej_scores`, `g_gpa_changed`): Kept private so external callers cannot tamper with session audit counters directly; they can only read them via `print_session_summary` or reset them via `reset_session`.

### `report_pkg`
* **Public:** `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report`.
* **Private (Body Only):**
  * `active_credits_total`: Computes the sum of credits across a student's `'Active'` enrollments (`R10`). Encapsulating this helper in the body guarantees that `tuition_for_student` and `student_transcript` share the exact same tuition-credit rule without duplicating SQL logic or cluttering the public API.

---

## 4. Answers to README Questions

### README Question 1 (Phase 1 - `reg_constants_pkg`)
 *Explain why this package has no body, and what would have to be recompiled if the tuition rate changed next year.*

* **Why there is no body:** `reg_constants_pkg` contains only compile-time constant declarations (`CONSTANT`) and declares no procedures, functions, or cursors that require executable implementation code. In Oracle PL/SQL, a package specification with no subprogram declarations is complete on its own and does not require a package body.
* **What must be recompiled if the tuition rate changes:** Changing `c_tuition_per_credit` in `reg_constants_pkg` modifies its **package specification**. When `reg_constants_pkg` is recompiled, Oracle marks its direct dependent package bodies-`reg_util_pkg`, `registrar_pkg`, and `report_pkg`-as `INVALID` (specifically `report_pkg`, which directly references `c_tuition_per_credit` for tuition calculations). Those dependent package bodies must be recompiled (either explicitly with `ALTER PACKAGE ... COMPILE BODY` or automatically by Oracle on their next invocation), while standalone callers of `report_pkg` do not need code changes because `report_pkg`'s specification did not change.

### README Question 2 (Phase 3 - `registrar_pkg` Initialization)
> *Explain when the initialization section runs, and what you observed when you called the package a second time in the same session and then again in a new session.*

* **When it runs:** The initialization section (`BEGIN ... END registrar_pkg;` at the end of the package body) runs **automatically once per database session, on the very first reference** to any public routine in `registrar_pkg`. It executes before the called procedure runs, capturing `SYSTIMESTAMP` and querying `COURSES` for the current semester.
* **Second call in the same session:** When calling `registrar_pkg` a second time in the same session, the initialization message (`registrar_pkg initialized for term: Fall 2024`) was **not printed again**. The package was already instantiated in that session's User Global Area (UGA) memory, and all private session counters retained their accumulated values from previous calls.
* **First call in a new session:** Opening a new database connection/session allocated a fresh UGA memory space. On the first call to `registrar_pkg` in that new session, the initialization section **executed again**, printing the initialization banner, capturing the new session start timestamp, and starting all activity counters at `0`.

### README Question 3 (Phase 5.1 - `ROLLBACK` vs. Session State)
> *After the ROLLBACK, run `print_session_summary` again (before `reset_session`). Explain why the counters did or did not go back to their earlier values.*

* **Observation:** After executing `ROLLBACK`, `print_session_summary` still displayed the exact same non-zero counters (`Enrollments ok: 1`, `Enrollments denied: 5`, `Scores recorded: 1`, `Scores rejected: 1`, `GPA recalculations: 1`) rather than reverting to `0`.
* **Why:** In Oracle Database, `ROLLBACK` undoes **transactional database changes** (DML operations on tables such as `ENROLLMENTS`, `STUDENTS`, `COURSES`, and `REGISTRAR_LOG`, which returned to 75 enrollments and 0 test log rows). However, PL/SQL package variables live in **session memory (UGA/PGA)** and are **non-transactional**-Oracle does not roll back in-memory PL/SQL variables when a SQL transaction rolls back. Therefore, `registrar_pkg.reset_session` must be called explicitly to clear the in-memory counters.

### README Question 4 (Phase 5.2 - Package Recompilation & Dependencies)
> *Explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.*

* **Separation of Interface and Implementation:** A package **specification** is the public contract (routine names, parameter names/datatypes/modes, and return types). Calling programs compile against the specification, not the body.
* **Changing the body only:** As long as the specification stays untouched, the public signature contract remains identical. Recompiling the package body updates internal logic without altering the dependency signature, so external callers remain `VALID` and do not need recompilation.
* **Changing the specification:** Modifying a routine's signature, removing a public element, or altering a constant in the specification changes the interface timestamp/signature stored in the Oracle data dictionary. Dependent objects become `INVALID` and must be recompiled to verify they still match the updated interface.

---

## 5. Challenges Faced & Lessons Learned

### Challenges Faced
1. **Pre-existing `REGISTRAR_LOG` Check Constraint (`ORA-02290`):** During Phase 5 integration testing, inserting rejected enrollment records initially raised `ORA-02290: check constraint (LECTURER.CHK_REGISTRAR_LOG_ACTION) violated` because an earlier table definition from Assignment 4 existed in the schema. Inspecting `USER_CONSTRAINTS` and aligning the allowed `ACTION` values (`'ENROLL'`, `'ENROLL_REJECTED'`, `'SCORE'`, `'SCORE_REJECTED'`, `'GPA_UPDATE'`) with `reg_constants_pkg` resolved the mismatch.
2. **Compilation Order & Invalid Package Bodies (`ORA-04063` / `PLS-00302`):** Compiling `registrar_pkg` before updating `reg_constants_pkg` or while `reg_util_pkg`'s body was invalid triggered `PLS-00302` and `ORA-04063` errors at runtime. Running scripts strictly in numerical order (`01` through `07`) and verifying `USER_OBJECTS` status after each build eliminated dependency errors.
3. **SQL Developer Script Execution vs. Statement Execution:** Running `06_integration_test.sql` with *Run Statement* (`Ctrl+Enter`) instead of *Run Script* (`F5`) prompted for bind variables (`:b_log_before`) because SQL\*Plus `VARIABLE` declarations require script execution mode.

### Lessons Learned
* **Centralizing Constants Prevents Drift:** Defining rules once in `reg_constants_pkg` ensured that rounding steps, GPA divisors, tuition rates, and status filters remained consistent across every package and matched the Phase 0 SQL baselines.
* **Overloading Eliminates Code Duplication:** Having `seats_left(VARCHAR2)` delegate to `seats_left(NUMBER)` and `enroll_student(..., VARCHAR2)` delegate to `enroll_student(..., NUMBER)` kept core query and validation logic in a single place.
* **Clear Transaction Boundaries (`R9`):** Keeping `COMMIT` and `ROLLBACK` out of all packaged routines allowed the entire 15-step integration test suite to execute inside one atomic transaction and roll back cleanly without polluting lab tables.