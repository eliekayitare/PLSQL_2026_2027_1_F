
## Registrar Module 2.0 - Assignment 5: packages

Names: Umulisa Rugira Cynthia | id: 29581
database development with pl/sql

In addition to adding an integration test and a package-management step, this reconstructs the assignment 4 registrar logic as four Oracle packages: constants, shared utility functions, the registrar actions, and reporting.

## The reliance of the four packages

Registrar_pkg and report_pkg employ reg_constants_pkg (constants only, no body), which is utilized by reg_util_pkg (shared read-only functions).

At the bottom is `reg_constants_pkg`; it contains all fixed values and is independent.
The constants for grade limits, the round step, the active status, etc are used by `reg_util_pkg`.
The util functions (`seats_left`, `student_name`, `round_score`, `letter_grade`) and the constants for rules and messages are both used by `registrar_pkg` in place of its own code.
- `report_pkg` makes use of the util functions (`format_rwf`, `letter_grade`, `seats_left`) and constants (tuition rate, active status).

While altering a body does not render the packages above it invalid, altering a lower package may.


## Question 1 — phase 1: 

reg_constants_pkg has no package body because it only contains constant declarations. It does not contain functions, procedures, or executable code that needs implementation.

If the tuition rate changes next year, we must update the constant in the package specification. Since other packages depend on this specification, the dependent packages may become invalid and need to be recompiled, including reg_util_pkg, registrar_pkg, and report_pkg where applicable.

 ## Question 2 — phase 3: 

The initialization section runs automatically the first time the package is referenced in a database session.
- first call: the package records the session start time, reads the current semester, and displays the package-loaded message.
- second call in the same session: the initialization section does not run again because the package has already been initialized.
- call in a new session: the initialization section runs again because each database session has its own package state.

## Question 3 — phase 5:

The counters do not return to their earlier values because package variables are stored in session memory, not in database tables.

ROLLBACK reverses database changes made during the transaction, such as enrollment records and log entries. However, it does not reverse changes made to package variables.

In this assignment, reset_session sets the counters to zero. Therefore, after executing reset_session, performing ROLLBACK will not restore the previous counter values. They remain zero until another procedure updates them.

## Question 4 — phase 5

The package specification contains the public elements that other programs use, such as function and procedure names, parameters, and return types.

The package body contains the implementation of those elements.

When only the package body changes, the public interface remains the same, so dependent objects can continue using it without needing recompilation.

However, when the specification changes, the public interface may also change. Objects that depend on that interface may become invalid and need recompilation.

## Public vs. Private Elements

| Package | Public Elements (Specification) | Private Elements (Body) & Rationale |
| :--- | :--- | :--- |
| **`reg_constants_pkg`** | All constants (`c_grade_a..d`, `c_tuition_per_credit`, `c_status_active`, etc.) | **None** (specification-only package; shared system constants). |
| **`reg_util_pkg`** | `letter_grade`, `round_score`, `student_name` (overloaded), `seats_left` (overloaded), `format_rwf` | **None** (stateless, read-only helper functions safe for external callers). |
| **`registrar_pkg`** | `enroll_student` (overloaded), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | • **`can_enroll`**: Internal eligibility check; keeps validation strictly inside `enroll_student` so rules cannot be bypassed.<br>• **`log_action`**: Enforces consistent audit formatting and prevents unauthorized direct writes to `REGISTRAR_LOG`.<br>• **Session state (`g_enrolled_cnt`, start time, semester)**: Protects internal counters from manual tampering; accessible only via `print_session_summary` and `reset_session`. |
| **`report_pkg`** | `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` | **None** (all reporting and tuition calculations are external interfaces meant for staff/tests). 

## Lessons learned

- How to organize PL/SQL code into packages to make it reusable and easier to maintain.
- How to use public and private elements to control access to package operations.
- How to apply business rules when enrolling students, recording scores, and calculating GPAs.
- How to use cursors to retrieve and process records for reports.
- How to use package variables, initialization, and transaction control work in Oracle PL/SQL.

## Challenges faced
- Understanding the difference between package specifications and package bodies, especially public and private elements.
- Implementing the enrollment rules in the correct order to prevent invalid registrations.
- Using overloaded functions with different parameter types.
- Managing cursors when generating student transcripts and course reports.
- Understanding why ROLLBACK reverses database changes but does not reset package session counters.