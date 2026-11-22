# registrar module 2.0 - packages (assignment 5)

Hirwa Kayihura Kevin | **id:** 29019
database development with pl/sql

This rebuilds the assignment 4 registrar logic as four oracle packages - constants, shared utility functions, the registrar operations, and reporting - and adds an integration test and a package-management phase on top.

## how to run

These scripts expect the assignment 4 base tables (`students`, `courses`, `enrollments`) to already exist. Run the scripts in order on the lecturer user in xepdb1:

```
01_setup_and_baseline.sql
02_reg_constants_pkg.sql
03_reg_util_pkg.sql
04_registrar_pkg.sql
05_report_pkg.sql
06_integration_test.sql
07_package_management.sql
```

Turn on output first with `set serveroutput on`.

## how the four packages depend on each other

```
reg_constants_pkg      (constants only, no body)
        
        is used by
   reg_util_pkg         (shared read-only functions)
        
        is  used by
   registrar_pkg   and   report_pkg
```

- `reg_constants_pkg` is at the bottom: it holds every fixed value and depends on nothing.
- `reg_util_pkg` uses the constants for grade bounds, the round step, the active status, etc.
- `registrar_pkg` uses both: the constants for rules and messages, the util functions (`seats_left`, `student_name`, `round_score`, `letter_grade`) instead of its own code.
- `report_pkg` uses the constants (tuition rate, active status) and the util functions (`format_rwf`, `letter_grade`, `seats_left`).

Changing a lower package can invalidate the packages above it; changing a body does not.

## public vs private, and why

| element | where | why |
|---|---|---|
| `can_enroll` | private in `registrar_pkg` body | It is an internal eligibility check; callers only need `enroll_student`, which already applies it. Keeping it private stops anyone enrolling around the rules. |
| `log_action` | private in `registrar_pkg` body | The audit trail must be written the same way every time; no outside code should write log rows directly. |
| session counters, start time, semester | private package variables in the body | They are internal state; the only supported way to see them is `print_session_summary`, and the only way to clear them is `reset_session`. |

Everything else (the enroll/score/gpa procedures, the util functions, the tuition functions and reports) is public because other programs and the lecturer's test call them.

## readme question 1 (phase 1)

**Why does `reg_constants_pkg` have no body, and what would be recompiled if the tuition rate changed next year?**

The package is only a list of `constant` declarations. A body exists to hold the code of procedures and functions or to initialise private state; a constants-only specification has neither, so there is nothing to put in a body. If the tuition rate changed we would edit one line in the specification and recompile it. Because the specification changed, oracle marks everything that depends on it as invalid - `reg_util_pkg`, `registrar_pkg` and `report_pkg` - and they recompile automatically the next time they run. The rate still lives in just one place.

## readme question 2 (phase 3)

**When does the initialization section run, and what happened on the second call in the same session and in a new session?**

The initialization section runs once per session, the first time anything in `registrar_pkg` is touched. The first call printed `registrar_pkg loaded for Fall 2024` and set the start time. Calling the package a second time in the same session did **not** print that line again and did **not** reset the start time - the package was already instantiated for that session. Opening a new session and calling the package printed the line again with a new start time, because package state lives per session.

## readme question 3 (phase 5)

**After the rollback, why did the counters not go back to their earlier values?**

The counters are package variables held in session memory (the pga), not table rows. `rollback` only undoes database changes - the inserts into `enrollments` and `registrar_log`. It does not touch package state, so `print_session_summary` after the rollback still showed enrolled 1, rejected 5, and so on. Only `reset_session` sets them back to zero.

## readme question 4 (phase 5)

**Why does changing a package body not force callers to recompile, while changing the specification can?**

Other programs only depend on the specification - the names, parameters and return types they call. The body is the hidden implementation. Recompiling the body keeps the same interface, so dependents stay valid. Changing the specification (adding a parameter, changing a type, removing a routine) changes the contract, so oracle invalidates every dependent and they must recompile.

## lessons learned

- A constants package removes every magic number and turns a rule change into a one-line edit.
- Overloading lets one name (`enroll_student`, `student_name`, `seats_left`) serve two input styles, and oracle resolves the version by the argument types.
- Package state is per session and is not transactional, which is why the summary survives a rollback.
- A package initialization block runs on first use of the package, not when it compiles - to capture `registrar_pkg loaded for Fall 2024` you have to actually call the package in the session, not just recompile it.
- Because every routine now lives inside a package, the phase 7 cleanup can drop every remaining standalone function and procedure without touching the working system the packages are a different object type and stay valid.

## challenges faced

- Getting the `can_enroll` rule order right so each test returns the expected first failing reason.
- Pulling the course level out of the course code with `substr(v_code, -3)` to catch 500-level courses, instead of hardcoding course ids.
- Making `01_setup` and `07_management` safe to re-run on a fresh database (check `user_tables`, loop-drop standalone objects).
- Matching an overloaded subprogram's spec to its body on parameter names, not just types - `student_name` threw `PLS-00323` until the number version used the same name (`p_student_id`) in both the spec and the body.