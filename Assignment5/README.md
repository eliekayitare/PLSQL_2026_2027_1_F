# Assignment 5 – Registrar Module 2.0 (Packages)

**Course:** INSY 8311 – Database Development with PL/SQL, AUCA
**Author:** Munezero Sandra | **ID:** 28759

Registrar Module 2.0 rebuilds the Assignment 4 module as four packages. Run the scripts in number order as the lecturer user in XEPDB1

| Script                      | Phase | What it does                                                                                                   |
| --------------------------- | ----- | -------------------------------------------------------------------------------------------------------------- |
| `01_setup_and_baseline.sql` | 0     | Creates `REGISTRAR_LOG`, `REGISTRAR_LOG_SEQ` and `ENROLLMENT_SEQ` only if missing; runs the 3 baseline queries |
| `02_reg_constants_pkg.sql`  | 1     | Constants package (specification only)                                                                         |
| `03_reg_util_pkg.sql`       | 2     | Shared read-only functions with overloading                                                                    |
| `04_registrar_pkg.sql`      | 3     | Enrollment, scores, GPA, session state                                                                         |
| `05_report_pkg.sql`         | 4     | Tuition, transcript, course report                                                                             |
| `06_integration_test.sql`   | 5.1   | Tests P1–P15 in one transaction, ended by ROLLBACK                                                             |
| `07_package_management.sql` | 5.2   | Status, dependencies, recompile, retire old objects                                                            |

## 1. How the four packages depend on each other

```
reg_constants_pkg   (no dependencies; specification only)
      ^        ^        ^
      |        |        |
reg_util_pkg   |        |      uses constants (grades, step, status values)
      ^        |        |
      |        |        |
registrar_pkg -+        |      uses reg_util_pkg + reg_constants_pkg
      ^                 |
      |                 |
report_pkg -------------+      uses reg_util_pkg + reg_constants_pkg
```

- `reg_constants_pkg` is at the bottom: nothing is below it.
- `reg_util_pkg` depends on `reg_constants_pkg`.
- `registrar_pkg` depends on `reg_util_pkg` (names, rounding, grades, seats) and `reg_constants_pkg`.
- `report_pkg` depends on `reg_util_pkg` and `reg_constants_pkg`. It does **not** depend on `registrar_pkg`, so the reports can be changed without touching the enrollment logic

Creation order is therefore 02, 03, 04, 05.

## 2. Public and private elements, and why

| Package             | Public (in the specification)                                                                     | Private (body only)                                                            |
| ------------------- | ------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| `reg_constants_pkg` | all `c_*` constants                                                                               | none (no body)                                                                 |
| `reg_util_pkg`      | `letter_grade`, `round_score`, `student_name` (2), `seats_left` (2), `format_rwf`                 | none                                                                           |
| `registrar_pkg`     | `enroll_student` (2), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | `can_enroll`, `log_action`, the five counters, `g_session_start`, `g_semester` |
| `report_pkg`        | `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report`               | none                                                                           |

Justification of every private element:

- **`can_enroll`** – it is only a building block of `enroll_student`. Callers should receive the decision through the message of `enroll_student`, which also logs and counts it. If anyone could call `can_enroll` directly they could get a decision that was never logged. Proof: test P14 (PLS-00302).
- **`log_action`** – it writes to `REGISTRAR_LOG`. If it were public, any program could write fake log entries and the log would no longer be trustworthy (R8).
- **Counters `g_enrolled`, `g_enroll_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates`** – only the package's own procedures should change them, so the summary cannot be falsified. They are read through `print_session_summary` and cleared through `reset_session`
- **`g_session_start`** – set only by the initialization section; no outside code should change the start time
- **`g_semester`** – read once from `COURSES` by the initialization section and used in the enrollment message. Nothing outside needs it
- **The constant `c_advanced_level` (500)** is public (a constant, not private) because the "500-level" boundary is a fixed value of rule R4 and the module must define each fixed value once

`reg_util_pkg` and `report_pkg` have no private elements because every function in them is meant to be used by other programs and from SQL

## 3. Answers to the README questions

### Question 1 (Phase 1) – why has `reg_constants_pkg` no body, and what must be recompiled if the tuition rate changes?

A package body is needed only when the specification declares something that has code: a procedure, a function or a cursor
`reg_constants_pkg` declares only constants. A constant is fully defined by its declaration (`c_tuition_per_credit CONSTANT NUMBER := 150000;`), so there is nothing to implement, and Oracle accepts a specification without a body

If the tuition rate changes next year, the value is edited **once**, in the specification, and the specification is recompiled. Because the other packages read that constant, the objects that depend on the specification become INVALID: `report_pkg` (its body uses `c_tuition_per_credit`) and, through the same dependency, `reg_util_pkg` and `registrar_pkg`, which also reference `reg_constants_pkg`. Oracle recompiles invalid objects automatically the next time they are used, or I can recompile them myself with `ALTER PACKAGE ... COMPILE`. No other code has to be edited. (In Assignment 4 the value 150,000 was repeated in several routines)

### Question 2 (Phase 3) – when does the initialization section run?

The initialization section (the `BEGIN ... END registrar_pkg;` at the end of the body) runs **once per session**, the first time anything in the package is used in that session: the first call to any public routine or the first read of a public variable. It does not run again for later calls in the same session, because the package is already loaded into that session's memory

What I observed (fill in from your own run):

- First call in the session: the line `registrar_pkg loaded for [semester]` was printed. **[write the semester you saw]**
- Second call in the same session: **[expected: nothing was printed again, and the session start time in the summary stayed the same]**
- First call in a new session (new connection/worksheet): **[expected: the message was printed again, with a new start time]**

Package variables are private to each session, so each session has its own counters and its own start time.

### Question 3 (Phase 5) – why were the counters not reset by the ROLLBACK?

ROLLBACK undoes changes made to **database tables** that belong to the current transaction (the new enrollment, the score, the GPA, the log rows, the status and max_students changes). The package counters are **variables in the session's memory**, not rows in a table, so they are not part of the transaction and ROLLBACK does not touch them. After the ROLLBACK, `print_session_summary` still showed Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1, even though the enrollment itself no longer existed. **[confirm that this is what your own output showed]** Only `reset_session`, or ending the session, sets them back to zero. This is also the reason the summary is only a "what happened in this working session" report and not a record of what is in the database

(In `06_integration_test.sql` the summary after the ROLLBACK is printed before `reset_session` (P13), as the question requires. The ROLLBACK is placed right after P12 for this reason; P13 and P14 do not change any data, so this does not change the single-transaction rule.)

### Question 4 (Phase 5) – why does changing a body not force callers to recompile, while changing a specification can?

Oracle records dependencies between a caller and the **specification** of a package, because the specification is the only part the caller can see: the names, parameters and types of the public routines. The body is hidden implementation. When I change a body (for example fix a calculation in `registrar_pkg`), the specification stays exactly the same, so every caller compiled against it is still correct, and it stays VALID; only the body itself is recompiled. That is why `ALTER PACKAGE registrar_pkg COMPILE BODY` leaves the callers VALID

When I change a specification (add a parameter, rename a function, change a constant), the caller's compiled code may no longer match, so Oracle marks all dependent objects INVALID and they must be recompiled (automatically on next use, or manually). A body change can also make the package's own session state be discarded (ORA-04068 in other sessions that were using it), but that is a different issue from recompiling callers

## 4. Assumptions about the lab database

- Enrollment IDs come from `ENROLLMENT_SEQ`; script 01 creates it, starting after the highest existing `enrollment_id`, if it does not exist
- "Current semester" is the semester that most rows of `COURSES` belong to
- `c_pass_mark` equals the lower bound of D (60), as rule R6 says "below 60 is F"
- `seats_left` returns max_students minus Active enrollments without lower limit; `can_enroll` treats 0 or less as COURSE FULL
- The stored `grade` of old rows may differ from rule R6 (for example 88 stored as A). The reports always compute the letter with `letter_grade`, never from the stored grade
- Script 07 drops **every** standalone function and procedure in the schema (they are the objects the packages replace, as shown by Phase 0.3). Anything that should stay can be added to `v_keep` in step 4c

## 5. Lessons learned

- A package specification is a contract: once other code (or other students' tests) call it, names, modes and order of parameters must not change
- Defining each fixed value once in `reg_constants_pkg` removes whole classes of bugs, because the grading scale, the rate and the status names can no longer disagree between routines
- Overloading lets one name serve two ways of finding a record, and the second version should call the first so the logic is not duplicated (`seats_left`, `enroll_student`)
- Package state lives in the session, not in the database, so it behaves very differently from table data under ROLLBACK.
- Public functions that are meant for SQL must not change data

## 6. Challenges faced

- Package constants cannot be written directly inside a plain SQL statement only inside PL/SQL, so verification queries use the package functions instead
- Making the baseline scripts safe on both a fresh database and one that already has the Assignment 4 objects
- Proving the private-function error (PLS-00302) without stopping the whole script: the script calls it through dynamic SQL and keeps the plain call commented out for the screenshot
- Keeping the integration test in one transaction: DDL commits, so no DDL is allowed between the setup and the ROLLBACK
