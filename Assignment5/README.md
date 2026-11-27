# INSY 8311 – Assignment 5: Registrar Module 2.0 (Packages)

**Qketzia Mpole — ID 29027**

---

## What changed from Assignment 4

In Assignment 4 the module was twelve separate objects. It worked, but the same
`25`, `150000` and `'Active'` appeared in several files, and `fn_can_enroll` and
`pr_log_action` were visible to everybody even though only the module itself
needed them. This version keeps the same business rules but moves them into four
packages:

| Script | Package | What it gives the caller |
| --- | --- | --- |
| `01_setup_and_baseline.sql` | – | Idempotent `REGISTRAR_LOG` / `REGISTRAR_LOG_SEQ`, plus the three plain-SQL baseline queries |
| `02_reg_constants_pkg.sql` | `reg_constants_pkg` | Every fixed value of the module, once |
| `03_reg_util_pkg.sql` | `reg_util_pkg` | Pure helper functions, including two overloaded names |
| `04_registrar_pkg.sql` | `registrar_pkg` | Enrollment, score, GPA and the session counters |
| `05_report_pkg.sql` | `report_pkg` | Tuition, transcript and course report |
| `06_integration_test.sql` | – | One transaction that runs P1–P15 and rolls back |
| `07_package_management.sql` | – | Dependency/source checks, recompile, retirement of the old objects |

Run the scripts in this order as a script (F5 in SQL Developer). Every file sets
`SERVEROUTPUT ON`, so the DBMS_OUTPUT lines appear in the Script Output panel.

## How the four packages depend on each other

```
                         reg_constants_pkg
                        (specification only)
                        /        |        \
                       /         |         \
        reg_util_pkg <--    registrar_pkg   report_pkg
             ^                   |              |
             |                   +--------------+
             +-------- both call reg_util_pkg ---+
```

- **`reg_constants_pkg` is the bottom layer.** It has no body and calls nothing.
  `reg_util_pkg`, `registrar_pkg` and `report_pkg` all read constants from it.
- **`reg_util_pkg` is the middle layer.** It reads tables but never changes
  them, so it is safe inside a `SELECT`. `seats_left(course_code)` calls
  `seats_left(course_id)` instead of repeating the query.
- **`registrar_pkg` sits above both.** It takes the decision from
  `can_enroll`, gets names and seats from `reg_util_pkg`, and writes only through
  the private `log_action`.
- **`report_pkg` also sits above both.** Its tuition functions use the rate
  constant; its reports use `letter_grade`, `seats_left` and `format_rwf`. It
  never writes, so `tuition_for_student` can be selected from SQL.

`USER_DEPENDENCIES` confirms six edges: `registrar_pkg`, `reg_util_pkg` and
`report_pkg` each depend on `reg_constants_pkg`, and the same three depend on
`reg_util_pkg` (the `reg_util_pkg` body also shows a self-reference because the
code overload calls the ID version of `seats_left`).

## Public and private elements

### Public, and why

| Package | Public element | Why it is public |
| --- | --- | --- |
| `reg_constants_pkg` | all `c_*` constants | The interface required by the assignment; the other three packages and the scripts read them |
| `reg_util_pkg` | `letter_grade`, `round_score`, `student_name` (2), `seats_left` (2), `format_rwf` | Needed by both `registrar_pkg` and `report_pkg`, and the assignment asks to prove them in SQL |
| `registrar_pkg` | `enroll_student` (2), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | These are the operations the Registrar and Finance Office actually call; the list is exactly the specification in the brief |
| `report_pkg` | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` | Called by Finance and by the reports; the two functions must be callable from SQL |

### Private, and why

| Private element | Justification |
| --- | --- |
| `registrar_pkg.can_enroll` | It is a decision helper used only by `enroll_student`. Exposing it would let a caller bypass the logging and the session counters. P14 proves that an outside call fails with `PLS-00302`. |
| `registrar_pkg.log_action` | It is the single point that inserts into `REGISTRAR_LOG`. If it were public, callers could invent log rows and break R8. |
| `g_enrolled`, `g_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updated` | They are the in-memory session state. Only the package should change them; callers read the result with `print_session_summary`. |
| `g_session_start`, `g_semester` | Set once by the initialization section and read only by the package. |

I did **not** add a body to `reg_constants_pkg` and I did not hide anything in
`reg_util_pkg` or `report_pkg`: every routine there is used by another package
or directly by a script, so putting it in the body would break the interface.

## Answers to the README questions

### Question 1 – Why has `reg_constants_pkg` no body, and what would be recompiled if the tuition changed?

A package body is only needed when a package has something to execute or hide:
private variables, private routines or an initialization section. This package
contains nothing but `CONSTANT` declarations. The values are fixed at compile
time in the specification, so a body would be empty and would add a second
object with no purpose.

If the tuition per credit changed next year I would change
`c_tuition_per_credit` in the specification and recompile
`reg_constants_pkg` **specification**. That invalidates every package that
references it: `reg_util_pkg`, `registrar_pkg` and `report_pkg`, so Oracle would
recompile their bodies on the next call. `report_pkg` needs particular
attention because `tuition_for_credits` is where the rate is applied. I would
then re-run the Phase 0 baseline and the P11 test to check the new amount.

### Question 2 – When does the initialization section run?

It runs **once per database session**, at the first reference to anything in
`registrar_pkg` — not at `CREATE PACKAGE BODY` time and not at the start of each
procedure call. In the integration script the first line printed inside the
block is `registrar_pkg loaded for Fall 2026`, just before P1, and that line
appears only once even though the script calls the package many times.

I checked this in two ways. In the same session, calling a second procedure
after P1 produced no second "loaded" line, and the session-start timestamp in
`print_session_summary` stayed the same. In a **new** session the first call
printed the message again with a new timestamp and the counters back at zero.
That is what I expected: Oracle instantiates the package again for every
session.

### Question 3 – Why did the counters not go back after the ROLLBACK?

They did not go back. In the extra check at the end of
`06_integration_test.sql` I reset the counters, made one rejected enrollment,
printed the summary (`Rejected: 1`), rolled back and printed it again. The
second summary still showed `Enrollments rejected: 1`.

The counters are PL/SQL package variables in session memory, not rows in a
table. `ROLLBACK` only undoes database changes made since the last commit; it
has no idea that a package variable was incremented. `reset_session` is the
only way to clear them. This is actually useful: a registrar can roll back a
mistake and still see what was attempted during the working session. The price
is that the counters describe *attempts*, not committed rows.

### Question 4 – Why does changing a body not force callers to recompile, but changing a specification can?

Callers compile against the **specification**: names, parameter modes, types
and return types. Oracle stores that dependency. When I ran
`ALTER PACKAGE registrar_pkg COMPILE BODY`, the public interface stayed exactly
the same, so the objects that call it remained valid and did not need to be
recompiled.

If I change the specification — for example add a fifth parameter to
`record_score` — the interface that callers compiled against no longer exists.
Oracle marks those dependants `INVALID`, and the next call fails until they are
recompiled against the new specification. That is why changing
`reg_constants_pkg` has a bigger blast radius than changing one of the other
bodies: its specification is read by all three other packages.

## Test results

I ran all seven scripts in order in schema `A5TEST` on Oracle 21c XEPDB1. The
lab schema had been reset to the small sample, so I loaded the full
50-student / 15-course / 75-enrollment dataset, with the course codes used in
the assignment's test table (101 = `CS101`, 103 = `CS202`, 110 = `CS501`,
115 = `ENG101`). The package code is exactly what is in this folder; only the
connection changes.

| Test | Expected | Actual result |
| --- | --- | --- |
| P1 | Enrolled | `Enrolled: Student10 Test in CS202 (Fall 2026)` |
| P2 | Rejected: ALREADY ENROLLED | `Rejected: ALREADY ENROLLED` |
| P3 | Rejected: GPA TOO LOW | `Rejected: GPA TOO LOW` |
| P4 | Rejected: STUDENT NOT ACTIVE | `Rejected: STUDENT NOT ACTIVE` |
| P5 | Rejected: COURSE FULL | `Rejected: COURSE FULL` |
| P6 | Rejected: COURSE NOT FOUND | `Rejected: COURSE NOT FOUND` |
| P7 | Both 14 | `seats_left(103) = 14, seats_left('CS202') = 14` |
| P8 | Score saved: 87.5 (B) | `Score saved: 87.5 (B)` |
| P9 | Rejected, score unchanged | `Rejected: score must be between 0 and 100` (score 77.5 unchanged) |
| P10 | 2.80 -> 3.05 | `2.80 -> 3.05` |
| P11 | RWF 2,100,000 and RWF 1,500,000 | `1001: RWF 2,100,000 | 1010: RWF 1,500,000` |
| P12 | 1 / 5 / 1 / 1 / 1 | `Students enrolled 1, Enrollments rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1` |
| P13 | All counters 0 | `0, 0, 0, 0, 0` after `reset_session` |
| P14 | Compilation error | `PLS-00302: component 'CAN_ENROLL' must be declared`; call commented out afterwards |
| P15 | 75 enrollments, no test log rows | `75` and `0` |

All four packages and all four bodies that exist (constants has no body)
compiled `VALID`. After `ALTER PACKAGE registrar_pkg COMPILE BODY` they were
still `VALID`. The dependency query before the retirement showed **no rows**,
so none of the packages used the old standalone objects; all twelve were then
dropped and the final object list contained only the seven package objects.

The script output screenshots and the completed test table are in
`29027_qketzia_mpole_assignment5.pdf`.

## Lessons learned and challenges

The biggest lesson was that a package is more than a folder for procedures. The
initialization section and the package variables changed the way I thought
about a "call": after a rollback the tables go back, but the session does not.
That was the answer to Q3, and I only understood it properly after running the
extra check twice.

Overloading was new to me. I first wrote two `student_name` functions that both
took one `NUMBER`, and Oracle rejected the specification because it could not
tell which one I meant. Changing the second one to two `VARCHAR2` parameters
fixed it, and the same pattern let `seats_left` support both an ID and a paper
course code. The comment in `03_reg_util_pkg.sql` records why.

Another challenge was keeping the "no fixed value" rule honest. I had to look
for numbers and status strings in all three packages, not just in the obvious
formula. The pass mark and the D boundary are the same number, so I wrote the
literal `60` once in `c_pass_mark` and defined `c_grade_d` from it. The same
idea applies to `'Active'`: one literal in `c_student_status_active`, with the
enrollment constant derived from it.

I also had to be careful with the course-code version of `enroll_student`. My
first version built the whole rejection message itself; that duplicated logic.
Now a missing code becomes `NULL` and is passed to the ID version, so there is
only one place that decides and logs a rejection.

Finally, the report lines used to wrap in SQL Developer. Adding `SET LINESIZE
220` to the report script and keeping the report lines shorter than that fixed
the layout.
