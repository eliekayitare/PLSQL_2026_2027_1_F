# Assignment 5: Registrar Module 2.0 – Packages

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Benjamin Mpano (20251SEN283)
**Branch:** `20251SEN283_benjamin_mpano_assignment5`

## 1. What is in this folder

| File | Phase | Purpose |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Keeps or creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, then runs the three baseline queries (tuition, grade distribution, current objects) |
| `02_reg_constants_pkg.sql` | 1 | `reg_constants_pkg`: specification only, every fixed value of the module |
| `03_reg_util_pkg.sql` | 2 | `reg_util_pkg`: shared read-only functions, with overloaded `student_name` and `seats_left` |
| `04_registrar_pkg.sql` | 3 | `registrar_pkg`: enrollment, scores and GPA, private routines, session state and initialization |
| `05_report_pkg.sql` | 4 | `report_pkg`: tuition functions, student transcript and course report |
| `06_integration_test.sql` | 5 | Integration test P1–P15 in one transaction, ending with `ROLLBACK` |
| `07_package_management.sql` | 5 | Package status and source lines, dependencies, body recompilation, retirement of the Assignment 4 objects |
| `README.md` | | This file |
| `20251SEN283_benjamin_mpano_assignment5.pdf` | | Report: the code of every package, a screenshot of every test output, the completed test table |

## 2. Environment

- Database: Oracle Database XE 21c (Docker container), pluggable database `XEPDB1`.
- Client: SQL Developer.
- Schema: user `lecturer` with `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, `DEPARTMENTS`, plus `REGISTRAR_LOG`.

## 3. How to run the scripts

1. Connect to `XEPDB1` as `lecturer`.
2. Run the scripts with F5 in the order of their numbers, `01` to `07`. Each package uses the packages created before it.
3. `01` creates the log table and sequence only when they are missing, and every package uses `CREATE OR REPLACE`, so `01` to `05` can be run again.
4. `06` ends with `ROLLBACK`, so the lab data is the same after it runs. No package commits or rolls back (rule R9).
5. `07` drops the Assignment 4 standalone objects only if they exist, so it also runs on a fresh database.

## 4. The four packages

| Package | Body | Public elements | Rules |
|---|---|---|---|
| `reg_constants_pkg` | No | Constants `c_*`: grade bounds and letters, pass mark, score range and step, GPA divisor, maximum and decimals, 500-level and minimum GPA, tuition rate and currency, Active status values, the five log action names | R1, R3–R8, R10 |
| `reg_util_pkg` | Yes | `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf` | R3, R5, R6, R10 |
| `registrar_pkg` | Yes | `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | R1–R9 |
| `report_pkg` | Yes | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` | R3, R6, R10 |

### 4.1 Dependencies (from `USER_DEPENDENCIES`, script `07`)

| Package used | Used by | Type of the user |
|---|---|---|
| `REG_CONSTANTS_PKG` | `REGISTRAR_PKG` | PACKAGE BODY |
| `REG_CONSTANTS_PKG` | `REG_UTIL_PKG` | PACKAGE BODY |
| `REG_CONSTANTS_PKG` | `REPORT_PKG` | PACKAGE BODY |
| `REG_UTIL_PKG` | `REGISTRAR_PKG` | PACKAGE BODY |
| `REG_UTIL_PKG` | `REG_UTIL_PKG` | PACKAGE BODY |
| `REG_UTIL_PKG` | `REPORT_PKG` | PACKAGE BODY |

`reg_constants_pkg` is at the bottom: it uses nothing and is used by the three other packages. `reg_util_pkg` is in the middle: it reads the constants and is used by `registrar_pkg` and `report_pkg`. `registrar_pkg` and `report_pkg` are at the top and do not use each other, so the reports can be changed without touching the enrollment code and the other way round. The scripts are numbered in this order, so every package already exists when the next one is compiled.

The table shows that every user is a **package body**. No specification depends on another package, because the specifications only declare routine headings with `NUMBER` and `VARCHAR2` parameters. The row where `REG_UTIL_PKG` uses `REG_UTIL_PKG` is the normal dependency of a body on its own specification.

### 4.2 Public and private elements

Private elements (declared only in the package body):

| Package | Private element | Kind |
|---|---|---|
| `registrar_pkg` | `can_enroll` | Function |
| `registrar_pkg` | `log_action` | Procedure |
| `registrar_pkg` | `g_enrolled`, `g_enroll_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates` | Session counters |
| `registrar_pkg` | `g_session_start`, `g_semester` | Values set by the initialization section |

- **`can_enroll`**: it only answers whether an enrollment would be allowed. If it were public, a program could check it and then insert into `ENROLLMENTS` itself, skipping the log row and the counters. Keeping it private means the only way to enroll is `enroll_student`, which checks, enrolls and logs in one place. Test P14 proves it is hidden: calling it from outside fails with `PLS-00302`.
- **`log_action`**: if it were public, anyone could write fake rows into `REGISTRAR_LOG`, and the log would no longer be a reliable record of what the module did (R8). Private, it can only be called by the routines that actually performed the action.
- **The five counters**: if they were public variables, any program could change them and the session summary could not be trusted. They can only be changed by the public procedures and reset by `reset_session`.
- **`g_session_start` and `g_semester`**: they are set once by the initialization section and only read inside the package (in the summary and the enrollment message). No other program needs them.

The public routines are exactly the six the brief requires: the actions staff and other programs need (enroll by ID or by code, record a score, recalculate a GPA) and the two session routines. Everything a caller does not need stays in the body, so it can be changed later without changing the specification.

## 5. Design decisions

- **500-level check:** `can_enroll` takes the number from the course code with `REGEXP_SUBSTR` and cuts it to hundreds with `TRUNC(n, -2)` (501 becomes 500), then compares it with `c_advanced_level`. No 500 or 100 is typed in the package.
- **Current semester:** the initialization section takes the semester that most courses are offered in (`GROUP BY semester ORDER BY COUNT(*) DESC`). On my database this is Fall 2024.
- **One enrollment logic:** the course-code version of `enroll_student` only finds the course ID, in an inner block whose `NO_DATA_FOUND` handler covers only that lookup, and then calls the ID version. In the same way, `seats_left` by code calls `seats_left` by ID, and `student_name` by ID calls `student_name` by name parts.
- **GPA only on a real change:** `recalculate_gpa` updates the student and writes a `GPA_UPDATE` row only when the new GPA differs from the old one, and leaves the GPA as it is when no course is graded (R7).
- **Proof of the rollback without typing 75:** the test saves the number of enrollments and the highest log ID in bind variables before it starts. After the `ROLLBACK` it compares the count with the saved value and counts log rows with a higher ID. Sequences are never rolled back, so any row written by the test would have a higher ID.
- **Readable output:** `03_reg_util_pkg.sql` uses `COLUMN ... FORMAT` commands so the function results are not shown 4,000 characters wide. This changes only the display.

## 6. README questions

### Question 1 (Phase 1): Why does `reg_constants_pkg` have no body, and what would have to be recompiled if the tuition rate changed next year?

`reg_constants_pkg` only declares constants. A package body holds code (procedures, functions and an initialization section), and this package has none, so there is nothing to put in a body. Constants are fully defined in the specification.

If the tuition rate changed next year, I would change `c_tuition_per_credit` in the specification of `reg_constants_pkg` and recompile it. This is the only place the rate is typed. Because the specification changed, Oracle marks every object that depends on it as invalid: the bodies of `reg_util_pkg`, `registrar_pkg` and `report_pkg` (Step 2 of `07_package_management.sql`). They are recompiled automatically on their next call, or by hand with `ALTER PACKAGE ... COMPILE`. The code of those packages does not need to be edited.

### Question 2 (Phase 3): When does the initialization section run? What did you observe when you called the package a second time in the same session, and then in a new session?

The initialization section runs once per session, the first time any element of the package is used in that session (or the first time after the package is recompiled).

In my output (report, Figure 4), the first call printed `registrar_pkg loaded for Fall 2024` and set the start time to 12:49:26. When I called the package again in the same session, there was no new "loaded" line, the start time was still 12:49:26 and the counters still showed Enrolled 1, Rejected 3, Scores saved 1, Scores rejected 1, GPA updates 1. After I disconnected and reconnected (Figure 5), the summary showed a new start time, 12:58:39, and all counters at 0. The new session got its own fresh copy of the package state and the initialization section ran again.

### Question 3 (Phase 5): After the `ROLLBACK`, you ran `print_session_summary` again before `reset_session`. Did the counters go back to their earlier values? Why?

No, they did not. After the `ROLLBACK`, the enrollments were back to 70, but `print_session_summary` still showed `Enrolled 1` (the last block of `06_integration_test.sql`, Figure 8 of the report).

`ROLLBACK` undoes changes to database data: the rows inserted or updated in `ENROLLMENTS`, `STUDENTS`, `COURSES` and `REGISTRAR_LOG`. The counters are package variables. They live in the memory of my session, not in a table, so they are not part of the transaction and a rollback does not touch them. They only go back to 0 with `reset_session` or a new session. This is why the integration test calls `reset_session` at the start.

### Question 4 (Phase 5): Why does changing a package body not force the objects that call the package to be recompiled, while changing its specification can?

Other objects depend on a package's **specification**, not on its body. A caller only needs the names, parameters and return types of the public elements, which are all in the specification. The body is the implementation, and the callers cannot see it.

When only the body changes and is recompiled, the specification is unchanged, so nothing the callers rely on has changed and they stay valid. In Step 3 of `07_package_management.sql`, `ALTER PACKAGE registrar_pkg COMPILE BODY` changed the body's `LAST_DDL_TIME` from 11:03:15 to 13:40:29, while the specification stayed at 09:01:16 and both remained `VALID`.

When the specification changes, a public element may have been added, removed or changed. Oracle cannot assume the callers still fit, so it marks them invalid and recompiles them on their next use. Step 2 shows that the users of my packages are all package bodies, so a change to the specification of `reg_constants_pkg` or `reg_util_pkg` would invalidate those bodies, while a change to one of their bodies would not.

## 7. How I tested

I ran each script with F5 in order and checked its output before moving on. The screenshots are in the PDF report.

- **Phase 0:** the log table and sequence were kept from Assignment 4. I kept the tuition baseline and the grade distribution to compare them with Phase 4.
- **Phase 1:** `USER_OBJECTS` showed one `PACKAGE` row and no body, and a PL/SQL block printed every constant (a constant cannot be selected directly in SQL).
- **Phase 2:** one `SELECT` called every function on real rows, which proves they can be used in SQL. Both versions of `student_name` and `seats_left` gave the same results, and the edge cases (NULL score, unknown IDs and codes, rounding, untidy names) behaved as expected.
- **Phase 3:** a smoke test called every public routine, then rolled back. I also called the package again in the same session and in a new session for question 2.
- **Phase 4:** `tuition_for_student` matched the Phase 0 baseline for all ten students (`MATCH = YES`), and the Computer Science course report matched the Phase 0 grade distribution line by line.
- **Phase 5:** P1 to P15 all behaved as required. Inside the transaction the log had one row per action (1 `ENROLL`, 5 `ENROLL_REJECTED`, 1 `SCORE`, 1 `SCORE_REJECTED`, 1 `GPA_UPDATE`). After the `ROLLBACK` the enrollments were back to 70, there were no test rows in the log, student 1049 was Active and course 115 had 35 places again.

**Differences from the brief:** my lab database has 70 enrollments instead of 75. CS202 has one enrollment fewer, so P7 returns 15 instead of 14. Student 1010 has no enrollment before the test, so P10 gives 2.80 -> 3.50 instead of 3.05 (87.5 / 25) and P11 gives RWF 450,000 for 1010 (only the 3-credit CS202 from P1) instead of RWF 1,500,000. P15 compares with 70. The behaviour tested is the same.

## 8. Lessons learned

- A package separates what other programs may use (the specification) from how it works (the body). Hiding `can_enroll` and `log_action` made it impossible to enroll a student without the checks and the log, which standalone functions could not guarantee.
- Defining every fixed value once in a constants package makes a rule change a one-line change, but it also showed me that changing a specification invalidates everything that uses it.
- Overloading lets the same name accept an ID or a code. Oracle chooses the version from the number and type family of the arguments, so two versions with one `NUMBER` parameter each would not work.
- Package variables keep their values for the whole session and are not affected by `COMMIT` or `ROLLBACK`. The initialization section runs only once per session.
- `USER_OBJECTS`, `USER_SOURCE` and `USER_DEPENDENCIES` let me check the state of my code and retire old objects safely.

## 9. Challenges


- **Reading constants in SQL.** `SELECT reg_constants_pkg.c_gpa_max FROM dual` does not work, because a package constant cannot be used directly in SQL. I tested the constants from a PL/SQL block instead.
- **Unreadable output.** Script Output showed the `VARCHAR2` results of my functions 4,000 characters wide, so every row wrapped. I added `COLUMN ... FORMAT` commands to fix the display without changing the code.
- **Showing the recompilation.** `LAST_DDL_TIME` was displayed with the date only, so the time before and after looked the same. I used `TO_CHAR(last_ddl_time, 'YYYY-MM-DD HH24:MI:SS')`.
- **Lost output of the DROP.** I ran the management script a second time and lost the output where the old objects were dropped. I recreated the twelve Assignment 4 objects from my Assignment 4 branch and ran the retirement step again.
- **Time in the screenshots.** The times are two hours behind Kigali time because the Oracle container uses UTC.
