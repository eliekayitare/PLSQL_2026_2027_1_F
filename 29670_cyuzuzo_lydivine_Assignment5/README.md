# Assignment 5: Registrar Module 2.0

**Student Name:** Cyuzuzo Lydivine  
**Student ID:** 29670  
**Course:** PL/SQL Database Programming (`PLSQL_2026_2027_1_F`)  
**Database Environment:** Oracle XE (`XEPDB1`) / Oracle SQL Developer  

---

## 1. Overview

**Registrar Module 2.0** refactors standalone database procedures and functions into a modular, four-package PL/SQL architecture (`REG_CONSTANTS_PKG`, `REG_UTIL_PKG`, `REGISTRAR_PKG`, and `REPORT_PKG`). By centralizing business rules, encapsulating internal helper logic, and exposing clean overloaded interfaces, the system improves maintainability, auditability, and compilation independence.

---

## 2. Package Architecture & Dependencies

The four packages follow a strict layered dependency hierarchy from foundational configuration down to reporting and user-facing workflows:

```text
               +-----------------------+
               |   REG_CONSTANTS_PKG   |  (Layer 1: Business Rules & Constants)
               +-----------------------+
                  ^        ^        ^
                  |        |        |
         +--------+        |        +--------+
         |                 |                 |
+----------------+         |                 |
|  REG_UTIL_PKG  | <-------+--------+        |  (Layer 2: Shared Pure & Lookup Utilities)
+----------------+         |        |        |
         ^                 |        |        |
         |                 |        |        |
         +--------+--------+        |        |
                  |                 |        |
         +-----------------+        |        |
         |  REGISTRAR_PKG  |        |        |  (Layer 3: Core Transactional Logic & State)
         +-----------------+        |        |
                                    |        |
                           +-----------------+
                           |   REPORT_PKG    |  (Layer 4: Formatted Transcripts & Reports)
                           +-----------------+
```

### Dependency Breakdown

1. **`REG_CONSTANTS_PKG` (Zero Package Dependencies):**
   * Serves as the single source of truth for all business rule thresholds, status strings, tuition rates, and audit log action codes (`R1`, `R4`, `R5`, `R6`, `R7`, `R10`).
   * Depends on no other user packages.
2. **`REG_UTIL_PKG` (Depends on `REG_CONSTANTS_PKG`):**
   * References `c_grade_a`–`c_grade_d` in `letter_grade`, `c_score_round_step` in `round_score`, and `c_enrollment_status_active` in `seats_left`.
   * Provides reusable formatting and lookup utilities without modifying database state.
3. **`REGISTRAR_PKG` (Depends on `REG_CONSTANTS_PKG`, `REG_UTIL_PKG`, and `PR_LOG_ACTION`):**
   * Uses `REG_CONSTANTS_PKG` for validation boundaries (`c_score_min`, `c_score_max`, `c_500_level_min_gpa`, `c_gpa_divisor`, `c_gpa_max`), active status flags, and audit log action constants (`c_log_action_enroll`, `c_log_action_enroll_rejected`, `c_log_action_score`, `c_log_action_score_rejected`, `c_log_action_gpa_update`).
   * Calls `REG_UTIL_PKG.seats_left`, `REG_UTIL_PKG.round_score`, and `REG_UTIL_PKG.letter_grade` during enrollment and grading workflows.
   * Delegates audit persistence to the standalone `PR_LOG_ACTION` procedure via a private wrapper.
4. **`REPORT_PKG` (Depends on `REG_CONSTANTS_PKG` and `REG_UTIL_PKG`):**
   * Uses `REG_CONSTANTS_PKG.c_tuition_per_credit`, `c_enrollment_status_active`, and `c_grade_a`–`c_grade_d` for tuition calculations and grade distribution bucketing.
   * Uses `REG_UTIL_PKG.student_name`, `letter_grade`, `seats_left`, and `format_rwf` to format transcripts and departmental course reports.

---

## 3. Public vs. Private Elements & Design Rationale

Encapsulation ensures that external callers interact only with validated entry points while internal state and helper routines remain protected from accidental misuse.

### `REG_CONSTANTS_PKG`
* **Public Elements:** All constants (`c_grade_a`, `c_grade_b`, `c_grade_c`, `c_grade_d`, `c_pass_mark`, `c_score_min`, `c_score_max`, `c_score_round_step`, `c_gpa_divisor`, `c_gpa_max`, `c_500_level_min_gpa`, `c_tuition_per_credit`, `c_student_status_active`, `c_enrollment_status_active`, and the five `c_log_action_*` constants).
* **Private Elements:** None (specification-only package).
* **Why:** Constants must be publicly readable across all packages and SQL/PL/SQL test scripts so business rules are never hard-coded in multiple places.

### `REG_UTIL_PKG`
* **Public Elements:**
  * `letter_grade(p_score)`
  * `round_score(p_score)`
  * `student_name(p_student_id)` and overloaded `student_name(p_first_name, p_last_name)`
  * `seats_left(p_course_id)` and overloaded `seats_left(p_course_code)`
  * `format_rwf(p_amount)`
* **Private Elements:** None.
* **Why:** Every function in `REG_UTIL_PKG` is a stateless, side-effect-free utility designed to be called both inside SQL queries (e.g., `SELECT reg_util_pkg.letter_grade(score) ...`) and by higher-level packages (`REGISTRAR_PKG` and `REPORT_PKG`).

### `REGISTRAR_PKG`
* **Public Elements:**
  * `enroll_student(p_student_id, p_course_id, p_message)` and overloaded `enroll_student(p_student_id, p_course_code, p_message)`
  * `record_score(p_student_id, p_course_id, p_score, p_message)`
  * `recalculate_gpa(p_student_id)`
  * `print_session_summary`
  * `reset_session`
* **Private Elements (Package Body Only):**
  * **Session state variables:** `g_enrollments_count`, `g_rejections_count`, `g_scores_count`.
  * **Internal helper procedure:** `log_event(p_action, p_student_id, p_course_id, p_details)`.
* **Why:**
  * Keeping `g_enrollments_count`, `g_rejections_count`, and `g_scores_count` **private** prevents external callers from tampering with or corrupting session audit metrics directly; counters can only be incremented through validated business operations (`enroll_student`, `record_score`) and reset cleanly via `reset_session`.
  * Keeping `log_event` **private** guarantees that audit entries in `REGISTRAR_LOG` are only written as part of legitimate package transactions rather than forged by arbitrary external calls.

### `REPORT_PKG`
* **Public Elements:**
  * `tuition_for_student(p_student_id)`
  * `tuition_for_credits(p_credits)`
  * `student_transcript(p_student_id)`
  * `course_report(p_department DEFAULT NULL)`
* **Private Elements:** None.
* **Why:** All four subprograms represent official reporting interfaces required by administrators and SQL queries.

---

## 4. Phase README Questions & Answers

### Phase 1 — README Question 1
> **Question:** Explain why `REG_CONSTANTS_PKG` has no body, and what would have to be recompiled if the tuition rate changed next year.

* **Why `REG_CONSTANTS_PKG` has no body:**  
  In Oracle PL/SQL, a package body is only required when the package specification declares subprograms (procedures or functions) that need executable implementation code, or when private variables/initialization blocks (`BEGIN ... END`) are needed. `REG_CONSTANTS_PKG` declares **only public `CONSTANT` values** initialized directly in the package specification. Because there are no procedures, functions, or cursors to implement, Oracle does not require—and does not need—a `PACKAGE BODY`.
* **What would have to be recompiled if the tuition rate changed next year:**  
  Changing `c_tuition_per_credit` from `150000` to a new rate modifies the **package specification** of `REG_CONSTANTS_PKG`. In Oracle's dependency model:
  1. `REG_CONSTANTS_PKG` (Specification) is recompiled first.
  2. Because a package specification changed, Oracle marks all dependent objects as `INVALID`—specifically `REG_UTIL_PKG` (Specification & Body), `REGISTRAR_PKG` (Body), and `REPORT_PKG` (Body), along with any standalone views or PL/SQL units referencing `REG_CONSTANTS_PKG`.
  3. Those dependent objects (`REG_UTIL_PKG`, `REGISTRAR_PKG`, and `REPORT_PKG`) must be recompiled (either explicitly via `ALTER PACKAGE ... COMPILE` or automatically by Oracle on their next invocation). Notably, **no code inside `REPORT_PKG` or any calculation query needs to be edited**, because the rate is referenced dynamically via `reg_constants_pkg.c_tuition_per_credit`.

---

### Phase 3 — README Question (Session State, Overloading & Audit Delegation)
> **Question:** Explain how `REGISTRAR_PKG` maintains session state across multiple calls, how overloading resolves calls by course ID vs. course code, and why `PR_LOG_ACTION` is wrapped privately.

* **Maintaining Session State:**  
  Package-level variables declared in the package body (`g_enrollments_count`, `g_rejections_count`, `g_scores_count`) persist in the User Global Area (UGA) for the entire duration of a user's database session. Each call to `enroll_student` or `record_score` increments the appropriate counter in memory, allowing `print_session_summary` to report cumulative session totals until `reset_session` is called or the session disconnects.
* **Subprogram Overloading (`enroll_student`):**  
  `REGISTRAR_PKG` defines two public `enroll_student` procedures whose second parameter differs by datatype (`p_course_id IN NUMBER` vs. `p_course_code IN VARCHAR2`). Oracle resolves the target procedure at compile time based on the argument type passed by the caller. The `VARCHAR2` version looks up `course_id` from `COURSES` and delegates directly to the `NUMBER` version so all validation rules (`R1`, `R4`, duplicate check, seat capacity) live in one place without code duplication.
* **Private Audit Delegation (`log_event` → `PR_LOG_ACTION`):**  
  Inspecting `USER_ARGUMENTS` confirmed that `PR_LOG_ACTION` accepts `(P_ACTION, P_STUDENT_ID, P_COURSE_ID, P_DETAILS)`. Wrapping `PR_LOG_ACTION` inside a private `log_event` helper centralizes audit formatting and ensures every successful or rejected enrollment, score entry, and GPA update is consistently logged.

---

### Phase 5 — README Question 4
> **Question:** Explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.

* **Why changing a Package Body does NOT force callers to recompile:**  
  Oracle separates a package's **interface** (the Package Specification) from its **implementation** (the Package Body). External callers—such as other packages, triggers, or standalone procedures—depend **only on the Package Specification**, not on the Package Body. When you modify and recompile a package body (for example, fixing a bug or updating a constant reference inside `REGISTRAR_PKG` body), the public signatures (names, parameter counts, parameter modes, and return types) in the specification remain unchanged. Therefore, Oracle keeps all calling objects `VALID` and no downstream recompilation is triggered.
* **Why changing a Package Specification CAN force callers to recompile:**  
  The Package Specification defines the public contract that callers bind against during compilation. If you alter the specification (adding/removing parameters, changing parameter datatypes, renaming a public subprogram, or modifying a public constant declaration), that contract changes. Oracle immediately invalidates (`STATUS = 'INVALID'`) every dependent object that references the package specification so that type-checking and signature resolution can be re-verified when those dependents are recompiled.

---

## 5. Challenges Faced & How They Were Resolved

1. **Constant Naming Mismatch in `REGISTRAR_PKG` Body (Phase 5 Validation):**
   * *Challenge:* During Phase 5 object validation (`SELECT object_name, object_type, status FROM user_objects`), `REGISTRAR_PKG` specification was `VALID`, but `REGISTRAR_PKG` `PACKAGE BODY` appeared as `INVALID`. Inspecting `SHOW ERRORS PACKAGE BODY registrar_pkg` revealed that the body referenced `C_ACTION_ENROLL_REJECTED`, whereas `REG_CONSTANTS_PKG` defined the constant as `C_LOG_ACTION_ENROLL_REJECTED` (line 52 of `USER_SOURCE`).
   * *Resolution:* Updated the constant reference in `REGISTRAR_PKG` body to `reg_constants_pkg.c_log_action_enroll_rejected` and recompiled the package body, bringing all 6 package objects (`REG_CONSTANTS_PKG` spec, `REG_UTIL_PKG` spec & body, `REGISTRAR_PKG` spec & body, and `REPORT_PKG` spec & body) to `VALID` with zero errors.
2. **Matching Standalone Audit Procedure Signature (`PR_LOG_ACTION`):**
   * *Challenge:* Before compiling `REGISTRAR_PKG`, the exact parameter names, positions, and modes of the existing standalone `PR_LOG_ACTION` procedure needed to be verified so audit calls would not fail with parameter mismatch errors.
   * *Resolution:* Queried `USER_ARGUMENTS` (`WHERE object_name = 'PR_LOG_ACTION' AND package_name IS NULL`) to confirm the four `IN` arguments (`P_ACTION`, `P_STUDENT_ID`, `P_COURSE_ID`, `P_DETAILS`) and aligned the private `log_event` helper accordingly.
3. **Handling Ungraded Enrollments & Zero-Count Grades in `REPORT_PKG`:**
   * *Challenge:* Courses like `CS202` and `CS404` contained active enrollments with `NULL` scores, and most courses had zero `D` or `F` grades. A naive `COUNT(score)` would ignore ungraded students, while printing zero-count grade rows cluttered the report output.
   * *Resolution:* Used conditional `SUM(CASE WHEN enrollment_id IS NOT NULL AND score IS NULL THEN 1 ELSE 0 END)` to accurately count ungraded enrollments and conditionally printed grade lines only when their count exceeded zero, matching the baseline distribution from Phase 0.2(B).

---

## 6. Key Lessons Learned

* **Separation of Interface and Implementation:** Decoupling package specifications from package bodies drastically reduces cascading invalidations in Oracle databases, allowing bug fixes and logic refinements in production without breaking dependent modules.
* **Single Source of Truth for Business Rules:** Storing thresholds (`c_grade_a`–`d`, `c_tuition_per_credit`, `c_500_level_min_gpa`) in `REG_CONSTANTS_PKG` eliminates magic numbers and guarantees consistent rule enforcement across validation procedures and reporting queries.
* **Subprogram Overloading for Clean APIs:** Overloading `enroll_student` (by `course_id` vs. `course_code`) and `seats_left` / `student_name` provides flexibility for both SQL queries and PL/SQL callers while keeping core business logic centralized in a single implementation path.
* **Data Dictionary Verification (`USER_OBJECTS`, `USER_SOURCE`, `USER_ARGUMENTS`, `USER_ERRORS`):** Regularly querying Oracle's data dictionary views provides immediate visibility into compilation states, exact source line numbers, and dependency health.
