# INSY 8311 – Database Development with PL/SQL: Assignment 5

**Student Name:** MARARA Ishimwe
**Student ID:** 20251SEN045
**Group:** F

## 1. How the four packages depend on each other

* **reg_constants_pkg** depends on nothing. It only holds the fixed values (grade bounds, score range, GPA divisor, tuition rate, status and log action names).
* **reg_util_pkg** depends on reg_constants_pkg (it uses the grade bounds, rounding step, status value and currency).
* **registrar_pkg** depends on reg_constants_pkg and reg_util_pkg (it uses `seats_left`, `student_name`, `round_score` and `letter_grade`).
* **report_pkg** depends on reg_constants_pkg and reg_util_pkg (it uses the tuition rate, `format_rwf`, `seats_left` and `letter_grade`).

registrar_pkg and report_pkg do not depend on each other. Because of these dependencies the packages are created in the order 02, 03, 04, 05.

## 2. Public and private elements

**reg_constants_pkg**
* Public: all the constants.
* Private: none. The constants must be readable by every package, and they cannot be changed, so making them public is safe.

**reg_util_pkg**
* Public: `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf`.
* Private: none. Every function is used by the other packages or in SQL queries, and none of them changes data.

**registrar_pkg**
* Public: `enroll_student` (by course ID and by course code), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session`.
* Private:
  * `can_enroll`: if it were public, someone could check a student and then insert the enrollment by hand, without logging. Keeping it private forces every enrollment through `enroll_student`. Test P14 proves it cannot be called from outside (PLS-00302).
  * `log_action`: if it were public, anyone could write false rows into REGISTRAR_LOG.
  * `student_average`: it is only a helper step for `recalculate_gpa`.
  * The session counters, the start time and the semester: if they were public, any program could change them and the session summary would be wrong. Only the package's own procedures can change them.

**report_pkg**
* Public: `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report`.
* Private: none (the cursors are declared inside the procedures). Every routine is a service for staff.

## 3. Answers to the README questions

**Question 1 (Phase 1): Why does reg_constants_pkg have no body, and what must be recompiled if the tuition rate changes?**

A body is only needed for code, such as procedures, functions or cursors. This package only contains constants, and they get their values in the specification, so there is nothing to put in a body. If the tuition rate changes, only `c_tuition_per_credit` in reg_constants_pkg is edited. The packages that depend on it (reg_util_pkg, registrar_pkg and report_pkg) become invalid and are recompiled, automatically at their next call or with ALTER PACKAGE ... COMPILE. Their code does not have to be changed.

**Question 2 (Phase 3): When does the initialization section run, and what happened on a second call and in a new session?**

It runs once per session, the first time the package is used. On the first call it printed "registrar_pkg loaded for Fall 2024" and recorded the start time. On a second call in the same session nothing was printed and the start time stayed the same (2026-11-25 17:55:01 in all my test runs). In a new session it runs again: the message is printed again, the start time is new and the counters start at 0.

**Question 3 (Phase 5): After the ROLLBACK, did the counters go back to their earlier values?**

No. After the ROLLBACK, `print_session_summary` showed the same counters as before (all 0, because P13 had already reset them). ROLLBACK only undoes changes to data in tables. The counters are package variables kept in the session's memory, so ROLLBACK does not touch them. They only change through `reset_session` or when the session ends.

**Question 4 (Phase 5): Why does changing a package body not force the callers to be recompiled, while changing the specification can?**

Callers depend only on the specification: the names, parameters and return types they use. Changing the body does not change any of that, so the callers stay valid. Changing the specification can change it, so Oracle marks every dependent object invalid until it is recompiled.

## 4. Lessons Learned

* How to split a package into a specification (what other programs can use) and a body (how it works).
* Why fixed values should be defined once, in a constants package, so a rule change is a one-line edit.
* How private routines and variables stop people from bypassing the rules.
* How overloading lets staff enroll a student by course ID or by course code, while the logic exists only once.
* That package variables keep their values for the whole session and are not affected by ROLLBACK.
* That a DDL statement (CREATE, ALTER, DROP) commits the open transaction automatically.

## 5. Challenges Faced

* **The old log table.** My Assignment 4 REGISTRAR_LOG had a check constraint that rejected some of the action names, and the first test failed with ORA-02290. I updated the setup script so it replaces the old constraint with one that allows the five actions.
* **Substitution variable popup.** The first version of the test used `&v_max_log`, and SQL Developer asked for its value. I moved the whole test into one PL/SQL block with a local variable.
* **Data left from an earlier run.** An earlier test run was saved by mistake, because `ALTER PACKAGE` commits automatically. This changed the results of P1, P10 and P12, which I explained in the report. I learned to always end a test with ROLLBACK before running any DDL.
* **Package constants in SQL.** A package constant cannot be used directly in a plain SQL query, only inside PL/SQL, so the test query writes the tuition rate out.
