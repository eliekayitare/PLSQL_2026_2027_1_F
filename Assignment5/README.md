# Assignment 5 (Project): Registrar Module 2.0 – Packages — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Course:** INSY 8311 Database Development with PL/SQL
- **Branch:** `28820_lorie_altessa_uganje_assignment5`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer extension for VS Code (Oracle SQL Developer desktop also works)

## Files

The module is split into seven scripts that must be run in order.

| File | Phase | What it creates |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `registrar_log` and `registrar_log_seq` (only when missing), three baseline queries |
| `02_reg_constants_pkg.sql` | 1 | `reg_constants_pkg` — specification only, every fixed value of the module |
| `03_reg_util_pkg.sql` | 2 | `reg_util_pkg` — `letter_grade`, `round_score`, `student_name` (×2), `seats_left` (×2), `format_rwf` |
| `04_registrar_pkg.sql` | 3 | `registrar_pkg` — `enroll_student` (×2), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` |
| `05_report_pkg.sql` | 4 | `report_pkg` — `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` |
| `06_integration_test.sql` | 5 | One transaction test script (P1–P15); all changes are rolled back at the end |
| `07_package_management.sql` | 5 | Package status and dependencies, recompilation, drops the Assignment 4 objects |
| `README.md` | — | This file |
| `28820_lorie_altessa_uganje_assignment5.pdf` | — | Report: package code, test screenshots, completed test table |

## How the Module Is Organised

The Assignment 4 standalone functions and procedures are replaced by four packages in the `lecturer` schema. Packaged routines never `COMMIT` or `ROLLBACK` (R9); the calling script decides. Public functions never change data, so they can be called from SQL.

| Package | Spec | Body | Public elements | Private elements | Uses |
|---|---|---|---|---|---|
| `reg_constants_pkg` | Yes | No | All `c_` constants (grade bounds, letters, score range and step, GPA divisor/max/decimals, 500-level minimum GPA, tuition rate, currency, `'Active'`, five log actions) | — | — |
| `reg_util_pkg` | Yes | Yes | `letter_grade`, `round_score`, `student_name` (×2), `seats_left` (×2), `format_rwf` | — | `reg_constants_pkg` |
| `registrar_pkg` | Yes | Yes | `enroll_student` (×2), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | `can_enroll`, `log_action`, five session counters, `g_session_start`, `g_semester` | `reg_constants_pkg`, `reg_util_pkg` |
| `report_pkg` | Yes | Yes | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` | — | `reg_constants_pkg`, `reg_util_pkg` |

The dependency chain (from `USER_DEPENDENCIES` in `07_package_management.sql`):

- `REG_UTIL_PKG` body uses `REG_CONSTANTS_PKG`
- `REGISTRAR_PKG` body uses `REG_CONSTANTS_PKG` and `REG_UTIL_PKG`
- `REPORT_PKG` body uses `REG_CONSTANTS_PKG` and `REG_UTIL_PKG`
- Inside `registrar_pkg`: `enroll_student` (by code) calls `enroll_student` (by id), which calls `can_enroll` and `log_action`; `can_enroll` calls `reg_util_pkg.seats_left`
- Inside `reg_util_pkg`: `seats_left` (by code) calls `seats_left` (by id); `student_name` (by id) calls `student_name` (by parts)
- Inside `report_pkg`: `tuition_for_student` calls `tuition_for_credits`

Only the package **bodies** depend on the other packages; no specification depends on another package.

## How to Run the Code

### Step 1 — Install the requirements
1. Install **Oracle Database 21c XE** and make sure the database service is running.
2. Install **VS Code** with the **Oracle SQL Developer extension** (or install Oracle SQL Developer desktop).

### Step 2 — Get the files
Clone the class repository (https://github.com/eliekayitare/PLSQL_2026_2027_1_F) and check out the branch `28820_lorie_altessa_uganje_assignment5`. The SQL files are in the `Assignment5/` folder.

### Step 3 — Connect to the database

| Setting | Value |
|---|---|
| Hostname | `localhost` |
| Port | `1521` |
| Service name | `XEPDB1` |
| Username / Password | `lecturer` (the user that owns the course tables) |

Click **Test**, then **Connect**.

### Step 4 — Make sure the course tables exist
The scripts **do not create** the course tables. Run the class setup script first. In my database it gives:

| Table | Rows |
|---|---|
| `STUDENTS` | 50 |
| `COURSES` | 15 |
| `ENROLLMENTS` | 70 |
| `EMPLOYEES` | 40 |
| `DEPARTMENTS` | 6 |

The assignment expects 75 enrollments; my database has 70. The `COURSES` table must have a `semester` column, because `registrar_pkg` reads the current semester from it.

### Step 5 — Run the code
Open each script and press **F5** (Run Script), in this order: `01` → `02` → `03` → `04` → `05` → `06` → `07`.

Notes:

- Use **F5**, not Ctrl + Enter. The scripts have many statements and PL/SQL blocks ending with `/`, and `06` uses a `VARIABLE` bind variable that only works in script mode.
- `SET SERVEROUTPUT ON` is at the top of each script, so `DBMS_OUTPUT` messages appear in the Script Output tab.
- Run `07` last: it permanently drops the Assignment 4 `FN_` / `PR_` objects.

### Step 6 — What changes the data

| Script | What it changes | Can it be rerun? |
|---|---|---|
| 01 | Creates `registrar_log`, `registrar_log_seq` and `enrollment_seq` only when missing; existing ones and their rows are kept. | Yes |
| 02–05 | Only create or replace packages. The test queries and reports only read data. | Yes |
| 06 | Test conditions and P1–P13 change data in one transaction; `ROLLBACK` undoes all of it. | Yes, same results every time |
| 07 | Recompiles the `registrar_pkg` body and drops the old standalone objects (DDL, committed automatically). | Yes (a second run drops nothing) |

After everything has run, the course tables are exactly as they were at the start. Only the four packages remain, and the Assignment 4 objects are gone. Sequences are not rolled back, so `enrollment_seq` and `registrar_log_seq` move forward after each test run.

**To start over**, run the class setup script again, then run the scripts again.

### Step 7 — Results of the integration test (Phase 5)

Run of `06_integration_test.sql` on my database:

| Test | Call | Expected result | Actual result |
|---|---|---|---|
| P1 | `enroll_student(1010, 103, ...)` | Enrolled | Enrolled: Jack Anderson in CS202 (Fall 2024) |
| P2 | `enroll_student(1001, 'CS101', ...)` | Rejected: ALREADY ENROLLED | Rejected: ALREADY ENROLLED |
| P3 | `enroll_student(1016, 'CS501', ...)` | Rejected: GPA TOO LOW | Rejected: GPA TOO LOW |
| P4 | `enroll_student(1049, 104, ...)` | Rejected: STUDENT NOT ACTIVE | Rejected: STUDENT NOT ACTIVE |
| P5 | `enroll_student(1020, 'ENG101', ...)` | Rejected: COURSE FULL | Rejected: COURSE FULL |
| P6 | `enroll_student(1030, 'XX999', ...)` | Rejected: COURSE NOT FOUND | Rejected: COURSE NOT FOUND |
| P7 | `seats_left(103)` and `seats_left('CS202')` | Both return 14 | Both return 15 |
| P8 | `record_score(P1 enrollment, 87.3, ...)` | Score saved: 87.5 (B) | Score saved: 87.5 (B) (enrollment 101) |
| P9 | `record_score(5, 105, ...)` | Rejected, score unchanged | Rejected: score 105 out of range (0-100), score unchanged (still 80) |
| P10 | `recalculate_gpa(1010, ...)` | 2.80 -> 3.05 | 2.80 -> 3.50 |
| P11 | `tuition_for_student(1001)` and `(1010)` | RWF 2,100,000 and RWF 1,500,000 | RWF 2,100,000 and RWF 450,000 |
| P12 | `print_session_summary` | Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1 | Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1 |
| P13 | `reset_session`, then `print_session_summary` | All counters 0 | All counters 0 |
| P14 | `registrar_pkg.can_enroll(1010, 103)` from outside | PLS-00302 | PLS-00302: component 'CAN_ENROLL' must be declared |
| P15 | After ROLLBACK | 75 enrollments, no test rows in REGISTRAR_LOG | 70 enrollments (same as before the test), 0 test rows in REGISTRAR_LOG |

Log rows written during the test (before the ROLLBACK): ENROLL 1, ENROLL_REJECTED 5, SCORE 1, SCORE_REJECTED 1, GPA_UPDATE 1 (9 rows).

> **Note on P7, P10, P11 and P15:** my database has 70 enrollments instead of the 75 the test table assumes. Student 1010 has no enrollment before the test, so after P1 the student has only CS202 (3 credits → RWF 450,000) and one graded score (87.5 / 25 = 3.50), and CS202 has one more free seat (15). The rule checks and messages are the same as expected.

## Phase 0 Baseline vs Packages

**Tuition:** `report_pkg.tuition_for_student` gave the same value as the Phase 0 tuition query for all ten students 1001–1010 (e.g. 1001 → 14 credits → RWF 2,100,000; 1010 → 0).

**Grade distribution:** `report_pkg.course_report('Computer Science')` gave the same counts as the Phase 0 grade-distribution query for all ten CS courses:

| Course | A | B | C | D | F | Ungraded |
|---|---|---|---|---|---|---|
| CS101 | 2 | 5 | 2 | 0 | 0 | 0 |
| CS201 | 4 | 4 | 0 | 0 | 0 | 0 |
| CS202 | 2 | 5 | 0 | 0 | 0 | 2 |
| CS301 | 1 | 4 | 1 | 0 | 0 | 0 |
| CS302 | 3 | 2 | 1 | 0 | 0 | 0 |
| CS401 | 1 | 2 | 0 | 0 | 0 | 0 |
| CS402 | 0 | 2 | 1 | 0 | 0 | 1 |
| CS403 | 1 | 2 | 1 | 0 | 0 | 0 |
| CS404 | 0 | 1 | 1 | 0 | 0 | 1 |
| CS501 | 2 | 0 | 0 | 0 | 0 | 0 |

## Package Management (Phase 5.2)

| Object | Type | Status | Source lines |
|---|---|---|---|
| `REG_CONSTANTS_PKG` | PACKAGE | VALID | 46 |
| `REG_UTIL_PKG` | PACKAGE | VALID | 18 |
| `REG_UTIL_PKG` | PACKAGE BODY | VALID | 134 |
| `REGISTRAR_PKG` | PACKAGE | VALID | 23 |
| `REGISTRAR_PKG` | PACKAGE BODY | VALID | 327 |
| `REPORT_PKG` | PACKAGE | VALID | 11 |
| `REPORT_PKG` | PACKAGE BODY | VALID | 163 |

`ALTER PACKAGE registrar_pkg COMPILE BODY` left both the spec and the body VALID. No package depended on the Assignment 4 objects, so the 12 `FN_` / `PR_` functions and procedures were dropped.

## README Questions

### Question 1 (Phase 1) — Why does `reg_constants_pkg` have no body, and what would be recompiled if the tuition rate changed next year?

The package is only a list of constant declarations. A body exists to hold the code of procedures and functions or to initialise private state; a constants-only specification has neither, so there is nothing to put in a body. If the tuition rate changed, I would edit one line in the specification and recompile it. Because the specification changed, Oracle marks everything that depends on it as invalid — the bodies of `reg_util_pkg`, `registrar_pkg` and `report_pkg` — and they recompile automatically the next time they are called. The rate still lives in just one place.

### Question 2 (Phase 3) — When does the initialization section run, and what happened on the second call in the same session and in a new session?

The initialization section runs once per session, the first time anything in `registrar_pkg` is used. The first call printed `registrar_pkg loaded for Fall 2024` and set the start time. Calling the package a second time in the same session did not print that line again and did not reset the start time — the package was already instantiated for that session. Opening a new session and calling the package printed the line again with a new start time, because package state belongs to each session.

### Question 3 (Phase 5) — After the ROLLBACK, why did the counters not go back to their earlier values?

The counters are package variables held in the session's memory, not table rows. ROLLBACK only undoes database changes — the inserts and updates in `ENROLLMENTS`, `STUDENTS`, `COURSES` and `REGISTRAR_LOG`. It does not touch package state, so `print_session_summary` after the ROLLBACK showed exactly the same values as just before it. In my test those values were all 0, because P13 had already called `reset_session`; the ROLLBACK did not bring back the earlier values (enrolled 1, rejected 5, ...). Only `reset_session` changes the counters.

### Question 4 (Phase 5) — Why does changing a package body not force callers to recompile, while changing the specification can?

Other programs only depend on the specification — the names, parameters and return types they call. The body is the hidden implementation. Recompiling the body keeps the same interface, so the dependents stay valid. Changing the specification (adding a parameter, changing a type, removing a routine) changes the contract, so Oracle invalidates every dependent and they must recompile.

## Lessons Learned

- A constants package removes every magic number and turns a rule change into a one-line edit.
- Overloading lets one name (`enroll_student`, `student_name`, `seats_left`) serve two input styles, and Oracle picks the version from the number and type of the arguments.
- Package state is per session and is not transactional, which is why the summary is not affected by a ROLLBACK.
- A package initialization section runs on the first use of the package, not when it compiles — to see `registrar_pkg loaded for Fall 2024` you have to actually call the package in the session, not just recompile it.
- Because the registrar logic now lives inside packages, the Phase 5 cleanup could drop all the old Assignment 4 `FN_` / `PR_` functions and procedures without breaking anything: the packages do not depend on them and stayed valid.

## Challenges

- Getting the `can_enroll` rule order right so each test returns the expected first failing reason.
- Finding the course level from the course code with `substr(v_course_code, -3, 1)` (the hundreds digit, compared with `c_restricted_level`) to catch 500-level courses, instead of hardcoding course IDs.
- Making `01_setup_and_baseline.sql` and `07_package_management.sql` safe to rerun on a fresh database (check `USER_TABLES` before creating, loop over `USER_OBJECTS` before dropping).
- Matching an overloaded subprogram's specification to its body on parameter names, not just types — `student_name` raised PLS-00323 until the number version used the same parameter name (`p_student_id`) in both the specification and the body.
