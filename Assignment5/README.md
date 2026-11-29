# Assignment 5 (Project): Registrar Module 2.0 – Packages

**Student Name:** Diane Iradukunda  
**Student ID:** 20251SEN123  
**Course:** INSY 8311 – Database Development with PL/SQL  
**Institution:** Adventist University of Central Africa (AUCA)  
**Dedicated Branch:** `20251SEN123_diane_iradukunda_assignment5`  

---

## 1. Project Overview & Modular Architecture

Registrar Module 2.0 reorganizes the standalone functions and procedures from Assignment 4 into four modular, cohesive PL/SQL packages. This architecture eliminates hardcoded business rules, enforces encapsulation, supports overloaded enrollment and lookup routines, and tracks session-level activity in memory without extra database writes.

### Package Dependency Hierarchy

```text
                  +-----------------------+
                  |   reg_constants_pkg   |  (Specification only - 0 dependencies)
                  +-----------------------+
                     ^        ^        ^
                     |        |        |
         +-----------+        |        +-----------+
         |                    |                    |
+-----------------+           |           +-----------------+
|  reg_util_pkg   | <---------+-----------|  registrar_pkg  |
+-----------------+           |           +-----------------+
         ^                    |
         |                    |
         +--------------------+
         |
+-----------------+
|   report_pkg    |
+-----------------+
```

* **`reg_constants_pkg` (Layer 0):** Standalone specification containing all fixed thresholds, grade boundaries, status codes, tuition rate, and audit log action names. It depends on no other database objects.
* **`reg_util_pkg` (Layer 1):** Depends on `reg_constants_pkg` and database tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`). Provides pure, SQL-callable formatting, rounding, grading, name lookup, and seat calculation helpers.
* **`registrar_pkg` (Layer 2):** Depends on both `reg_constants_pkg` and `reg_util_pkg`. Implements core transactional workflows (`enroll_student`, `record_score`, `recalculate_gpa`), private eligibility/audit helpers, and session state counters.
* **`report_pkg` (Layer 2):** Depends on both `reg_constants_pkg` and `reg_util_pkg`. Computes student tuition and produces formatted student transcripts and department course reports.

---

## 2. Public vs. Private Elements & Justification

| Package | Public Elements (Specification) | Private Elements (Body Only) | Design Justification |
| :--- | :--- | :--- | :--- |
| **`reg_constants_pkg`** | All `c_*` constants (`c_grade_a_min`, `c_tuition_per_credit`, `c_status_active`, `c_act_*`, etc.) | None (No body) | Exposing constants publicly allows all packages and verification scripts to share a single source of truth without hardcoding literals. |
| **`reg_util_pkg`** | `letter_grade`, `round_score`, `student_name` (2 overloads), `seats_left` (2 overloads), `format_rwf` | None | Every utility function is pure (read-only) and needed by both `registrar_pkg`, `report_pkg`, and SQL `SELECT` queries. |
| **`registrar_pkg`** | `enroll_student` (2 overloads), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | `can_enroll`, `log_action`, `g_enrolled_count`, `g_rejected_count`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates`, `g_session_start`, `g_current_semester` | **`can_enroll`** is hidden so external callers cannot bypass validation checks (Rules R1–R4). **`log_action`** is hidden so nobody can forge audit entries in `REGISTRAR_LOG` (Rule R8). **`g_*` variables** are hidden so counters can only be incremented by real workflow outcomes or reset via `reset_session`. |
| **`report_pkg`** | `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` | None | Both tuition functions are needed in SQL queries by the Finance Office, while the two reporting procedures serve registrar and department staff. |

---

## 3. Answers to Required README Questions

### Question 1 (Phase 1): Why `reg_constants_pkg` has no body, and what must be recompiled if the tuition rate changes next year?
* **Why there is no body:** In PL/SQL, a package body is only needed to implement executable subprograms (procedures/functions) or an initialization section declared in the specification. Because `reg_constants_pkg` consists strictly of compile-time `CONSTANT` declarations with assigned values, the specification alone is complete.
* **What must be recompiled if `c_tuition_per_credit` changes:** Changing a constant value modifies the **package specification** of `reg_constants_pkg`. In Oracle's dependency graph, altering a specification invalidates all dependent objects that reference it—specifically **`report_pkg`** (which computes tuition) and **`registrar_pkg`** (which references constants from the same specification). Oracle automatically recompiles those package bodies upon their next execution, or the DBA can recompile them manually with `ALTER PACKAGE ... COMPILE`.

### Question 2 (Phase 3): When does the initialization section run, and what was observed on a second call in the same session versus a new session?
* **When it runs:** The initialization block (`BEGIN ... END registrar_pkg;` at the end of the package body) runs **automatically once per database session**, triggered the very first time that session references any subprogram or element in `registrar_pkg`.
* **Second call in the same session:** Because `registrar_pkg` is already loaded in the session's UGA memory, the initialization section **does not execute again**. The message `'registrar_pkg loaded for [semester]'` is not repeated, and the private session counters retain their accumulated counts from earlier calls in that session.
* **First call in a new session:** Opening a separate SQL Developer connection establishes a new database session with fresh UGA memory. Calling `registrar_pkg` in that new session triggers the initialization section again, printing `'registrar_pkg loaded for [semester]'`, capturing a new `g_session_start` timestamp, and starting all counters at `0`.

### Question 3 (Phase 5): After `ROLLBACK`, why did `print_session_summary` counters not revert to their earlier values?
* Even after `ROLLBACK` undid all table DML changes (`ENROLLMENTS` returned to 75 rows and `REGISTRAR_LOG` had zero test rows), the counters printed by `print_session_summary` (`Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1`) remained unchanged. This happens because `ROLLBACK` only reverts transactional changes stored in database undo segments (tables and indexes). PL/SQL package variables live in private session memory (UGA/PGA) and are **non-transactional**, persisting until the session closes, the package is recompiled, or `reset_session` is called.

### Question 4 (Phase 5): Why does changing a package body not force callers to recompile, while changing its specification can?
* A package **specification** defines the public interface contract (routine names, parameter counts, modes, data types, and public constants) that external callers compile against. A package **body** encapsulates only internal implementation logic. When only the body changes (`ALTER PACKAGE registrar_pkg COMPILE BODY`), the public signatures remain identical, so Oracle keeps calling packages (`report_pkg`, anonymous blocks) `VALID` without cascading recompilation. Conversely, editing a package specification alters the public contract, forcing Oracle to mark dependent objects `INVALID` so they re-verify against the updated interface.

---

## 4. Verification Process, Challenges & Lessons Learned

### Verification Approach
1. **Baseline Comparison (Phase 0 vs. Phase 4):** Executed plain SQL queries for tuition (students 1001–1010) and Computer Science grade distribution first, then verified that `report_pkg.tuition_for_student` and `report_pkg.course_report('Computer Science')` produced identical figures.
2. **Encapsulation & Integration Testing (Phase 5):** Ran tests P1–P13 inside a single transaction, verified that calling private `registrar_pkg.can_enroll` externally raised `PLS-00302` (P14), and confirmed via `ROLLBACK` (P15) that no test rows persisted in `ENROLLMENTS` or `REGISTRAR_LOG`.
3. **DBA Lifecycle Management (Phase 5.2):** Audited `USER_OBJECTS`, `USER_SOURCE`, and `USER_DEPENDENCIES`, verified clean body recompilation, and safely dropped all standalone Assignment 4 functions and procedures once confirmed unused.

### Challenges Faced & Resolutions
* **Referencing Package Constants Directly in SQL:** Attempting to pass `reg_constants_pkg.c_tuition_per_credit` directly inside a SQL `SELECT` statement raised `ORA-06553: PLS-221` because Oracle's SQL engine cannot read PL/SQL package constants directly. *Resolution:* Wrapped the tuition rate inside the pure packaged functions `report_pkg.tuition_for_credits` and `report_pkg.tuition_for_student`.
* **Overload Signature Design:** Ensured `student_name` (`NUMBER` vs. `VARCHAR2, VARCHAR2`) and `seats_left` / `enroll_student` (`NUMBER` vs. `VARCHAR2`) differed in parameter count or data type family so Oracle could resolve every call unambiguously at compile time without `PLS-00307`.

### Key Lessons Learned
* Separating constants into a body-less specification (`reg_constants_pkg`) eliminates magic numbers and simplifies maintenance across multi-package modules.
* Delegating overloaded routines (`seats_left(course_code)` calling `seats_left(course_id)` and `enroll_student(course_code)` calling `enroll_student(course_id)`) prevents duplicate business logic.
* Keeping transaction control (`COMMIT` / `ROLLBACK`) outside packages (Rule R9) makes integration testing clean and repeatable.