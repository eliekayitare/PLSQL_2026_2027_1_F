# Assignment 5: Registrar Module 2.0 (Packages)

**Course:** INSY 8311 - Database Development with PL/SQL
**Student:** isingizwe hugue christopher  **ID:** 28541
**Branch:** 28541_isingizwe_hugue_christopher_assignment5

## 1. Overview

The Registrar Module from Assignment 4 was rebuilt as four packages. All fixed
values live in one constants package, internal routines are hidden, enrollment
works by course ID or course code, and a session summary is kept in memory
without writing anything extra to the database.

| Script | Phase | Content |
|---|---|---|
| 01_setup_and_baseline.sql | 0 | Log table (created only if missing) and 3 baseline queries |
| 02_reg_constants_pkg.sql | 1 | Constants package (specification only) |
| 03_reg_util_pkg.sql | 2 | Shared read-only functions, overloaded |
| 04_registrar_pkg.sql | 3 | Enrollment, scores, GPA, session state |
| 05_report_pkg.sql | 4 | Tuition, transcript, course report |
| 06_integration_test.sql | 5 | Test P1-P15, ends with ROLLBACK |
| 07_package_management.sql | 5 | Package listing, dependencies, recompile, drop old objects |

Scripts must be run in numeric order.

## 2. Package dependencies

```
reg_constants_pkg   (no dependencies: constants only)
      ^
      |-- reg_util_pkg      (uses the constants)
      |        ^
      |        |-- registrar_pkg   (uses constants + util)
      |        |-- report_pkg      (uses constants + util)
      |
      |-- registrar_pkg, report_pkg (also use the constants directly)
```

- `report_pkg` does **not** depend on `registrar_pkg`; both are independent users of the two lower packages.
- `registrar_pkg` also depends on the tables STUDENTS, COURSES, ENROLLMENTS, REGISTRAR_LOG and the sequences ENROLLMENT_SEQ and REGISTRAR_LOG_SEQ.
- Compile order: constants, util, registrar and report.

## 3. Public and private elements

### Public (in the specifications)
- `reg_constants_pkg`: all `c_*` constants.
- `reg_util_pkg`: `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf`. They are public because other packages and plain SQL queries need them.
- `registrar_pkg`: `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session`.
- `report_pkg`: `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report`.

### Private (body of `registrar_pkg` only) and why

| Private element | Reason it is private |
|---|---|
| `can_enroll` | It is the enrollment rule check. Calling it directly would bypass logging and the counters, so enrollment must go through `enroll_student`. |
| `log_action` | Rule R8: log rows must be written only by the module's own procedures. If anyone could call it, the audit trail could be falsified. |
| `g_enrolled`, `g_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates` | Session counters. Only the public procedures may change them, so the summary stays trustworthy. `reset_session` is the controlled way to clear them. |
| `g_session_start` | Set once by the initialization section. Nobody else should change the start time. |
| `g_semester` | Read once from COURSES in the initialization section and used in the enrollment message. |

`reg_constants_pkg`, `reg_util_pkg` and `report_pkg` have no private elements:
everything they contain is needed by other programs.

## 4. Design decisions

- **No fixed values in code:** grade bounds, score range, rounding step, GPA divisor and maximum, tuition rate, status values and log action names all come from `reg_constants_pkg`. I added `c_gpa_decimals` and `c_advanced_level` for the "2 decimals" in R7 and the "500-level" in R4.
- **Logic exists once:** the course-code version of `enroll_student` only finds the course ID and calls the ID version; `seats_left` (code) calls `seats_left` (ID); `student_name` (ID) calls `student_name` (parts); `tuition_for_student` calls `tuition_for_credits`.
- **R9:** no package contains COMMIT or ROLLBACK. The caller decides.
- **Functions are read-only:** all public functions can be used in SELECT statements.
- **Assumptions:** `ALREADY ENROLLED` is raised if any enrollment row exists for the student and course. The GPA is computed from all graded enrollments (as in Assignment 4). The 500-level check reads the level from the number in the course code. The Phase 0 grade distribution and `course_report` count all enrollments of a course.

## 5. README questions

### Question 1: Why does reg_constants_pkg have no body, and what must be recompiled if the tuition rate changes?
A package body is needed only to hold code for subprograms or an initialization
section. This package contains only constants, and a constant is fully defined
in the specification, so there is nothing for a body to contain. If next year's
tuition rate changes, I edit the single constant `c_tuition_per_credit` and
recompile the specification. Every program that references the package becomes
INVALID and must be recompiled: `reg_util_pkg`, `registrar_pkg` and
`report_pkg` (anything that uses the constant, directly or through another
package). The rate is changed in one line instead of in many routines.

### Question 2: When does the initialization section run?
It runs once per database session, the first time any element of
`registrar_pkg` is referenced in that session. After that, the package state is
kept in the session's memory.
**Observed:** The first call in a fresh session printed `registrar_pkg loaded for
Fall 2024`, and the summary showed Enrolled 1. A second call in the same session
printed no load message and the counters kept their values (Enrolled 1). In a new
session the load message was printed again and all counters started at zero.

### Question 3: After ROLLBACK, why did print_session_summary show the counters it did?
ROLLBACK undoes changes to the database (inserted and updated rows), but package
variables are stored in the session's memory, not in the database. So the
counters did **not** go back; they still showed Enrolled 1, Rejected 5, Scores
saved 1, Scores rejected 1 and GPA updates 1, even though the rows behind them
were rolled back.
**Observed:** The summary printed before the ROLLBACK and the one printed after it
were identical: Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA
updates 1, with the same session start time (2026-11-27 13:39:29). The database
itself was restored (P15): 75 enrollments before and after, 0 test rows in
REGISTRAR_LOG, student 1049 Active again, course 115 max_students back to 35 and
the P1 enrollment no longer existing. Only `reset_session` (P13) set the counters
back to 0.

### Question 4: Why does changing a package body not force callers to recompile, while changing its specification can?
Callers depend on the specification, which is the package's interface (names,
parameters, types). Changing only the body leaves that interface identical, so
Oracle does not invalidate the dependent objects, and they remain VALID. When
the specification changes, callers may rely on something that no longer exists
or has changed, so Oracle marks the dependents INVALID and they must be
recompiled.

## 6. Test results

The test runs in a single transaction: student 1049 is set to Suspended and
course 115 to max_students 3, the tests run, the session summary is printed, then
everything is rolled back.

| Test | Call | Expected | Actual | Pass |
|---|---|---|---|---|
| P1 | enroll_student(1010, 103, ...) | Enrolled | Enrolled: Jack Anderson in CS202 (Fall 2024) | Yes |
| P2 | enroll_student(1001, 'CS101', ...) | Rejected: ALREADY ENROLLED | Rejected: ALREADY ENROLLED | Yes |
| P3 | enroll_student(1016, 'CS501', ...) | Rejected: GPA TOO LOW | Rejected: GPA TOO LOW | Yes |
| P4 | enroll_student(1049, 104, ...) | Rejected: STUDENT NOT ACTIVE | Rejected: STUDENT NOT ACTIVE | Yes |
| P5 | enroll_student(1020, 'ENG101', ...) | Rejected: COURSE FULL | Rejected: COURSE FULL | Yes |
| P6 | enroll_student(1030, 'XX999', ...) | Rejected: COURSE NOT FOUND | Rejected: COURSE NOT FOUND | Yes |
| P7 | reg_util_pkg.seats_left(103) and seats_left('CS202') | 14 and 14 | 14 and 14 | Yes |
| P8 | record_score(P1 enrollment, 87.3, ...) | Score saved: 87.5 (B) | Score saved: 87.5 (B) | Yes |
| P9 | record_score(5, 105, ...) | Rejected, score unchanged | Rejected: score must be between 0 and 100 (score before = 80, after = 80) | Yes |
| P10 | recalculate_gpa(1010, ...) | 2.80 -> 3.05 | 2.80 -> 3.05 | Yes |
| P11 | report_pkg.tuition_for_student(1001) and (1010) | RWF 2,100,000 and RWF 1,500,000 | RWF 2,100,000 and RWF 1,500,000 | Yes |
| P12 | print_session_summary | Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1 | Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1 | Yes |
| P13 | reset_session, then print_session_summary | All counters 0 | All counters 0 | Yes |
| P14 | registrar_pkg.can_enroll(1010, 103) from outside the package | Compilation error PLS-00302 | PLS-00302: component 'CAN_ENROLL' must be declared | Yes |
| P15 | After ROLLBACK | 75 enrollments, no test rows in REGISTRAR_LOG | 75 enrollments (75 before); 0 test rows in REGISTRAR_LOG; student 1049 Active and course 115 max_students 35 restored | Yes |

## 7. Lessons learned

- Keeping every fixed value in `reg_constants_pkg` removed repeated numbers; a change such as the tuition rate is made in one line.
- Hiding `can_enroll` and `log_action` in the body protects the rules and the audit log (P14 showed PLS-00302 when I called `can_enroll` from outside).
- Overloading is resolved by the number, order and datatype of parameters, so each logic exists once and the other version just calls it.
- Package variables live in session memory: ROLLBACK restored the data (P15) but not the counters (P12), so `reset_session` is needed.
- Changing a specification invalidates callers; changing only a body does not.

## 8. Challenges faced

After the test ROLLBACK, the session counters were still 1, 5, 1, 1, 1 because package variables live in session memory, not in the database. I noted this behaviour in the README and used reset_session (P13) to clear them

To trigger STUDENT NOT ACTIVE and COURSE FULL I temporarily suspended student 1049 and set course 115 to 3 seats. I did all of it in one transaction and ended with ROLLBACK, then proved in P15 that the data was restored.

I first checked USER_DEPENDENCIES to confirm no package used the old standalone functions and procedures, and only then dropped them
