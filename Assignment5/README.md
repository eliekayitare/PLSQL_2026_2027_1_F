# Registrar Module 2.0 – PL/SQL Packages (INSY 8311)

**Author:** Mark Rwabuneza | **ID:** 28750 | **Branch:** `28750_mark_rwabuneza_assignment5`

---

## 1. How the Packages Work Together

This project replaces the 12 separate functions and procedures from Assignment 4 with 4 organized packages:

1. **`reg_constants_pkg`:** Stores all fixed values (grade limits, tuition rate of 150,000 RWF, active status, log labels) in one place. It does not depend on any other package.
2. **`reg_util_pkg`:** Contains helper functions (`letter_grade`, `round_score`, `student_name`, `seats_left`, `format_rwf`). Uses `reg_constants_pkg`.
3. **`registrar_pkg`:** Handles student enrollment, score updates, GPA recalculation, and session counters. Uses `reg_constants_pkg` and `reg_util_pkg`.
4. **`report_pkg`:** Calculates tuition and prints transcripts and department reports. Uses `reg_constants_pkg` and `reg_util_pkg`.

---

## 2. Public vs. Private Elements

| Package | Public (Anyone Can Call) | Private (Hidden Inside Body) & Why |
| :--- | :--- | :--- |
| **`reg_constants_pkg`** | All constants (`c_grade_a..d`, `c_tuition_per_credit`, `c_status_active`, etc.) | *None* (has no body). |
| **`reg_util_pkg`** | `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf` | *None* (all helpers are safe read-only functions). |
| **`registrar_pkg`** | `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | **`can_enroll`:** Hidden so users cannot bypass enrollment checks.<br>**`log_action`:** Hidden so users cannot fake entries in `REGISTRAR_LOG`.<br>**Session variables (`g_enrolled_cnt`, etc.):** Hidden so counters cannot be edited manually. |
| **`report_pkg`** | `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` | *None* (all reports and tuition tools are meant for staff to call). |

---

## 3. Answers to Assignment Questions

1. **Why does `reg_constants_pkg` have no body, and what happens if tuition changes next year?**
   It only holds constant values and no functions or procedures, so no body is needed. If `c_tuition_per_credit` is updated next year, Oracle marks the packages that use it (`report_pkg`, etc.) as `INVALID` and automatically recompiles them with the new rate when called—no other files need to be edited.
2. **When does the initialization section run, and what happens across calls and sessions?**
   It runs automatically once per database session the very first time `registrar_pkg` is called, printing `registrar_pkg loaded for Fall 2024` and setting the start time. Calling the package again in the same session skips this block and keeps adding to the counters. Opening a new session runs the block again and resets counters to 0.
3. **After `ROLLBACK`, why did `print_session_summary` counters not go back to zero?**
   `ROLLBACK` only undoes changes saved to database tables (`ENROLLMENTS`, `REGISTRAR_LOG`). Session counters live in PL/SQL session memory, not in a table, so `ROLLBACK` does not affect them.
4. **Why does changing a package body not force callers to recompile, while changing its specification can?**
   The specification is the public contract (routine names and parameters). Changing it can break callers, so Oracle forces dependent packages to recompile. The body only holds hidden internal code; recompiling it leaves the public contract untouched, so callers stay `VALID`.

---

## 4. How to Run
#### Prerequisites
* Oracle Database 19c / 21c / Express Edition (XE) with Pluggable Database `XEPDB1`.
* Connection authenticated under the `lecturer` schema user.
* Oracle SQL Developer, SQL*Plus, or Visual Studio Code with the Oracle Developer Tools extension.

#### Connect as `lecturer` in `XEPDB1` (Oracle 21c XE) and run the scripts in exact order:
1. `01_setup_and_baseline.sql` – Checks/creates `REGISTRAR_LOG` and runs baseline SQL checks.
2. `02_reg_constants_pkg.sql` – Creates `reg_constants_pkg`.
3. `03_reg_util_pkg.sql` – Creates `reg_util_pkg` and tests functions in SQL.
4. `04_registrar_pkg.sql` – Creates `registrar_pkg` with session state and startup block.
5. `05_report_pkg.sql` – Creates `report_pkg` and checks tuition and grade reports.
6. `06_integration_test.sql` – Runs tests `P1`–`P15` and rolls back all test data.
7. `07_package_management.sql` – Checks dependencies, recompiles `registrar_pkg` body, and drops old Assignment 4 objects.

---

## 5. Challenges & Lessons Learned

* **Challenge:** Calling `reg_constants_pkg.c_tuition_per_credit` directly inside a plain `SELECT` query caused `ORA-06553: PLS-221` because SQL cannot read PL/SQL package constants directly. Wrapping the math inside `report_pkg.tuition_for_student` solved it.
* **Lesson Learned:** Putting rules in one constants package and hiding sensitive procedures (`can_enroll`, `log_action`) inside a package body makes the database much safer and easier to update.