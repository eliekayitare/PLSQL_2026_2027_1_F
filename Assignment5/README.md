## Names: NIYOKWIZIGIRWA Carmel
## ID: 29559
### Course: INSY 8311 – Database Development with PL/SQL
### Branch Name: 29559_Carmel_Niyokwizigirwa_Assignment5

### 1. Project Overview

Registrar Module 2.0 refactors the standalone functions and procedures from Assignment 4 into four modular PL/SQL packages:
- reg_constants_pkg: Centralizes all fixed business constants and configuration values.
- reg_util_pkg: Provides pure, SQL-callable formatting and calculation functions, including overloaded versions.
- registrar_pkg: Manages core transactional operations (enrollments, scores, GPA updates), internal validation/logging, and session-level metrics.
- report_pkg: Generates student transcripts, department course reports, and tuition calculations.
### 2. Package Architecture and Dependencies

- reg_constants_pkg: Base dependency; has no dependencies on other custom packages.
- reg_util_pkg: Depends on reg_constants_pkg (for grade thresholds, score rounding step, active status, and tuition rate).
- registrar_pkg: Depends on both reg_constants_pkg and reg_util_pkg (for validation rules, rounding, grading, seat counts, and name formatting).
- report_pkg: Depends on both reg_constants_pkg and reg_util_pkg (for tuition rates, active status checks, letter grades, seat counts, and currency formatting).

### 3. Answers to Phase Questions

1. Explain why this package has no body, and what would have to be
recompiled if the tuition rate changed next year.
- reg_constants_pkg has no body because it only declares constants, and there is nothing to implement. If the tuition rate changed, I would edit the constant and recompile the specification, and every package that uses it would then need to be recompiled.

2. Explain when the initialization section runs, and what you observed when
you called the package a second time in the same session and then again in a new session.
- The initialization section runs once per session on my first reference to registrar_pkg. A second call in the same session won't run it again or reset counters, while a new session runs it fresh with counters at zero.

3. After the ROLLBACK, run print_session_summary again (before
reset_session). Explain why the counters did or did not go back to their earlier values.
- After ROLLBACK (before reset_session), the counters stay as they were during the test because package variables live in session memory, not database tables, so ROLLBACK only undoes table changes.

4. explain why changing a package body does not force the objects that call
the package to be recompiled, while changing its specification can.
- Changing a package body leaves the public interface untouched so callers stay valid, whereas changing a specification alters the contract and can invalidate dependent objects that must recompile.

### Challenges I Faced

- Forgeting a step before ROLLBACK: Running ROLLBACK or resetting the session before checking or capturing the output I needed, making me re-run the test block.
- Due to different procedure in another procedure or function in another i kept fogeting which one to end.

### Lesson Learned

- Centralizing rules saves time: Putting every constant in reg_constants_pkg instead of repeating values across scripts made updating and maintaining the code much cleaner.
- Encapsulation protects business logic: Hiding helper routines like can_enroll and log_action in the package body prevents callers from bypassing validation rules.
- Session state is separate from database transactions: Seeing how package variables persist in memory even after a ROLLBACK showed me the difference between session state and committed table data.