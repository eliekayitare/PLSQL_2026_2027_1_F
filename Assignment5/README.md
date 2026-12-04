# Assignment 5: Registrar Module 2.0

Student: Nyange Arnold | ID: 23094  
Branch: 23094_nyange_arnold_assignment5

For this assignment I had to rebuild my A4 registrar module using PL/SQL
packages instead of standalone objects. The rules are still R1 to R10, but
now everything is grouped into four packages:

- `reg_constants_pkg` holds all the fixed rule values.
- `reg_util_pkg` holds the helper functions that only read data.
- `registrar_pkg` handles enrollment, scores, GPA updates, and the audit log.
- `report_pkg` handles tuition and the two reports.

The main point was to stop hardcoding rule values everywhere and to show
things like overloading, private routines, package state, and how Oracle
handles package dependencies.

## Files and run order

Run them in order (F5 as script in SQL Developer):

| File | What it does |
| --- | --- |
| `01_setup_and_baseline.sql` | Creates `REGISTRAR_LOG` / `REGISTRAR_LOG_SEQ` if they are missing, then saves the baseline tuition, CS grade distribution, and the current objects. |
| `02_reg_constants_pkg.sql` | Creates `reg_constants_pkg` (spec only). This is where the grade cut-offs, score limits, GPA values, status/action names, and tuition rate live. |
| `03_reg_util_pkg.sql` | Creates `reg_util_pkg` (spec + body) with `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), and `format_rwf`. |
| `04_registrar_pkg.sql` | Creates `registrar_pkg`. Public: `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session`. Private: `can_enroll` and `log_action`. |
| `05_report_pkg.sql` | Creates `report_pkg` with `tuition_for_credits`, `tuition_for_student`, `student_transcript`, and `course_report`. |
| `06_integration_test.sql` | Runs P1 to P15 and ends with `ROLLBACK` so the lab data goes back to normal. |
| `07_package_management.sql` | Shows `USER_OBJECTS` / `USER_DEPENDENCIES`, does the spec-change invalid/valid demo, then drops the old A4 standalone routines. |

`01` is safe to rerun. `06` rolls back on purpose. `07` drops the old A4
standalone objects, so I only ran it once the package version was working.

## Q1. What is a package and why use one?

A package is a database object that puts related PL/SQL code together in one
place. It can hold constants, variables, procedures, and functions. Most
packages have a spec and a body.

I think the big reason to use one is organization. In A4 I had a bunch of
separate functions and procedures. Here the same logic is grouped by purpose.
It also gives you things standalone routines do not give you: overloading,
private helpers, package-level state, and one name space. For example,
`report_pkg` and `registrar_pkg` can both depend on `reg_util_pkg` without me
copying the same helper code again.

## Q2. What is the difference between the specification and the body?

The spec is what the outside world can see. It lists the public procedures,
functions, constants, and their parameters. The body is where the actual code
goes. The body can also contain private things that are not declared in the
spec.

`reg_constants_pkg` only needed a spec because it is just constants.
The other three packages needed both.

I kept `can_enroll` and `log_action` private in `registrar_pkg` on purpose.
If they were public, someone could skip the checks or write a fake log row.
By keeping them private, the only way in is through `enroll_student` and the
other public procedures, so the rules and the audit trail stay consistent.

## Q3. What does package state and initialization do here?

Package variables stay alive for the whole session. In `registrar_pkg` I used
that for two things.

First, the initialization block runs once when the package is first loaded in
the session. It stores the session start time and reads the semester from the
`courses` table (`Fall 2024`), then prints:

`registrar_pkg loaded for Fall 2024`

Second, I keep five counters in memory:

- `v_enrolled`
- `v_rejected`
- `v_scores_saved`
- `v_scores_rejected`
- `v_gpa_updated`

`print_session_summary` shows them, and `reset_session` sets them back to
zero. If I open a new SQL session, the package loads again and the counters
start fresh. I also did not put any `COMMIT` or `ROLLBACK` inside the
packages (R9), so the caller decides.

## Q4. What happens when a package specification changes?

If you change a package spec, Oracle marks the body invalid, and other
dependent package bodies can also become invalid because they were compiled
against the old spec.

I showed this in `07_package_management.sql`. I removed `format_rwf` from the
`reg_util_pkg` spec on purpose. After that, the `reg_util_pkg` body and the
`report_pkg` body became `INVALID` (because `report_pkg` uses `format_rwf`).
Then I restored the real `03_reg_util_pkg.sql` and recompiled the affected
bodies, and everything went back to `VALID`.

`USER_DEPENDENCIES` also shows the package relationships clearly:
`registrar_pkg` and `report_pkg` depend on `reg_constants_pkg` and
`reg_util_pkg`.

About overloading: Oracle can tell overloads apart by parameter count/type.
That is why `student_name(number)` and `student_name(varchar2, varchar2)` work,
and why `seats_left(number)` and `seats_left(varchar2)` work. Two functions
with the same name and same parameter signature would not work.

## Design choices I made

- I put every fixed rule value in `reg_constants_pkg` (grades, limits, GPA
  divisor/cap, action names, active status, tuition rate). I also added
  `c_level_500` for the 500-level rule so I would not hardcode `5`.
- For the 500-level check, I did not check the first letter of `CS501`
  (that was a mistake I caught while testing). I used `regexp_replace` to
  pull out the digits and then checked the first digit.
- The public functions do not change data, so they can be called in SQL.
- `enroll_student` by course code just looks up the id and calls the id
  version. `seats_left` by course code does the same idea. That way the real
  logic is only written once.
- `log_action` is the only place that inserts into `REGISTRAR_LOG`.
- `recalculate_gpa` only updates when there is at least one graded score.
- No `COMMIT` / `ROLLBACK` inside packages, which is why the P15 rollback in
  the test works.

## What I tested and what happened

I ran scripts 01 to 07 in order on XEPDB1 and checked the output.

- The Phase 0 baselines matched the DB: student 1001 tuition was
  `RWF 2,100,000` and student 1010 was `RWF 1,050,000`.
- Phase 2 worked for all six functions in one SELECT (including both overloads).
- Phase 3 loaded fine and printed `registrar_pkg loaded for Fall 2024`.
- Phase 4 tuition output matched the baseline for students 1001 to 1010.
- P1-P6 gave the expected messages: Jack enrolled in CS202, Alice duplicate
  rejected, Paul rejected for GPA too low in CS501, 1049 rejected because I
  set the student to Suspended in the test, ENG101 rejected as course full
  (I temporarily set its max to 3 inside the test), Dan enrolled by course
  code, and `XX999` was rejected as course not found.
- P7 showed CS202 had 14 seats left after P1.
- P8 stored score `87.3` as `87.5` with grade `B`. P9 rejected `105` and the
  stored score stayed the same.
- P10 recalculated Alice from `3.80` to `3.53` ((92.5 + 88 + 87.5 + 85) / 4 =
  88.25, then 88.25 / 25 = 3.53).
- P11/P12 showed the same counts: 2 enrolled, 5 rejected, 1 score saved,
  1 score rejected, 1 GPA update.
- P13 showed Jack's tuition as `RWF 1,500,000` after the test enrollment.
- P14 (private call) gave `PLS-00302: component 'CAN_ENROLL' must be declared`,
  which is what I wanted.
- P15 rolled everything back. After rollback Jack had no CS202 enrollment,
  student 1049 was Active again, and `REGISTRAR_LOG` was empty.

## Problems I hit

- Oracle XE on this machine did not like selecting a package constant directly
  in SQL (`ORA-06553: PLS-221`). The constants still worked inside PL/SQL, so
  for SQL proof I used function calls like `format_rwf`.
- My first 500-level check was wrong because it looked at `C` in `CS501`
  instead of the number. The digit check fixed it.
- I had one compile error because I forgot to recompile `reg_constants_pkg`
  after adding `c_currency`, and another because I declared `v_started_at` as
  `systimestamp` (type issue). `USER_ERRORS` made both easy to find.
- SQL*Plus formatting is picky (`format 12` failed, I had to use `9999`).
- ENG101 was not actually full in the real data, so for the P5 "course full"
  test I temporarily changed its max inside the test and let the final
  rollback restore it.
