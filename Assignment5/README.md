# Assignment 5 (Project): Registrar Module 2.0 – Packages — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Course:** INSY 8311 Database Development with PL/SQL
- **Branch:** `28820_lorie_altessa_uganje_assignment5`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer extension for VS Code (Oracle SQL Developer desktop also works)

## Files

The module is split into seven scripts that must be run in order.

| File | Phase | What it creates / does |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `registrar_log` and `registrar_log_seq` (only if missing), three baseline queries |
| `02_reg_constants_pkg.sql` | 1 | `reg_constants_pkg` (specification only) |
| `03_reg_util_pkg.sql` | 2 | `reg_util_pkg` (spec + body) and the SELECT that calls every function |
| `04_registrar_pkg.sql` | 3 | `registrar_pkg` (spec + body) and the initialization demo |
| `05_report_pkg.sql` | 4 | `report_pkg` (spec + body), tuition comparison, transcripts, course reports |
| `06_integration_test.sql` | 5 | Tests P1–P15 in one transaction, rolled back at the end |
| `07_package_management.sql` | 5 | Package status, dependencies, recompilation, drops the Assignment 4 objects |
| `README.md` | — | This file |
| `28820_lorie_altessa_uganje_assignment5.pdf` | — | Report: package code, test screenshots, completed test table |

## How the Module Is Organised

### The four packages

| Package | Spec | Body | Uses |
|---|---|---|---|
| `reg_constants_pkg` | Yes | No | — |
| `reg_util_pkg` | Yes | Yes | `reg_constants_pkg` |
| `registrar_pkg` | Yes | Yes | `reg_constants_pkg`, `reg_util_pkg` |
| `report_pkg` | Yes | Yes | `reg_constants_pkg`, `reg_util_pkg` |

_(Describe in your own words how the packages depend on each other, and what you saw in the `USER_DEPENDENCIES` output of `07_package_management.sql`.)_

### Public and private elements

| Package | Public | Private |
|---|---|---|
| `reg_constants_pkg` | All `c_` constants | — |
| `reg_util_pkg` | `letter_grade`, `round_score`, `student_name` (×2), `seats_left` (×2), `format_rwf` | — |
| `registrar_pkg` | `enroll_student` (×2), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | `can_enroll`, `log_action`, the five counters, `g_session_start`, `g_semester` |
| `report_pkg` | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` | — |

_(Justify every private element: explain why each one is hidden.)_

## How to Run the Code

### Step 1 — Install the requirements
1. Install **Oracle Database 21c XE** and make sure the database service is running.
2. Install **VS Code** with the **Oracle SQL Developer extension** (or install Oracle SQL Developer desktop).

### Step 2 — Get the files
```bash
git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
cd PLSQL_2026_2027_1_F
git checkout 28820_lorie_altessa_uganje_assignment5
```
The SQL files are in the `Assignment5/` folder.

### Step 3 — Connect to the database

| Setting | Value |
|---|---|
| Hostname | `localhost` |
| Port | `1521` |
| Service name | `XEPDB1` |
| Username / Password | `lecturer` (the user that owns the course tables) |

Click **Test**, then **Connect**.

### Step 4 — Make sure the course tables exist
The scripts **do not create** the course tables. Run the class setup script first.

| Table | Rows |
|---|---|
| `STUDENTS` | _(fill in)_ |
| `COURSES` | _(fill in)_ |
| `ENROLLMENTS` | _(fill in, the test expects 75)_ |
| `EMPLOYEES` | _(fill in)_ |
| `DEPARTMENTS` | _(fill in)_ |

```sql
SELECT COUNT(*) FROM students;
SELECT COUNT(*) FROM enrollments;  -- 75 expected by the integration test
```

### Step 5 — Run the code
Open each script and press **F5** (Run Script), in this order: `01` → `02` → `03` → `04` → `05` → `06` → `07`.

Notes:

- Use **F5**, not Ctrl + Enter. `06_integration_test.sql` uses a `VARIABLE` bind variable that only works in script mode.
- `SET SERVEROUTPUT ON` is at the top of each script, so `DBMS_OUTPUT` messages appear in the Script Output tab.
- `07_package_management.sql` permanently drops the Assignment 4 `FN_` / `PR_` objects. Run it last.

### Step 6 — What changes the data

| Script | What it changes | Can it be rerun? |
|---|---|---|
| 01 | Creates `registrar_log`, `registrar_log_seq` (and `enrollment_seq`) only when missing. Existing ones are kept. | Yes |
| 02–05 | Only create or replace packages. The test queries and reports only read data. | Yes |
| 06 | Test conditions and P1–P13 in one transaction, then `ROLLBACK`. | Yes, same results every time |
| 07 | Recompiles `registrar_pkg` and drops the old standalone objects (DDL, auto-commit). | Yes (the second run drops nothing) |

## Phase 0 Baseline vs Packages

_(Paste or summarise your Phase 0 tuition and grade-distribution output, and say whether `report_pkg.tuition_for_student` and `report_pkg.course_report('Computer Science')` agreed with it.)_

## Integration Test Results (Phase 5)

| Test | Call | Expected result | Actual result |
|---|---|---|---|
| P1 | `enroll_student(1010, 103, ...)` | Enrolled | |
| P2 | `enroll_student(1001, 'CS101', ...)` | Rejected: ALREADY ENROLLED | |
| P3 | `enroll_student(1016, 'CS501', ...)` | Rejected: GPA TOO LOW | |
| P4 | `enroll_student(1049, 104, ...)` | Rejected: STUDENT NOT ACTIVE | |
| P5 | `enroll_student(1020, 'ENG101', ...)` | Rejected: COURSE FULL | |
| P6 | `enroll_student(1030, 'XX999', ...)` | Rejected: COURSE NOT FOUND | |
| P7 | `seats_left(103)` and `seats_left('CS202')` | Both return 14 | |
| P8 | `record_score(P1 enrollment, 87.3, ...)` | Score saved: 87.5 (B) | |
| P9 | `record_score(5, 105, ...)` | Rejected, score unchanged | |
| P10 | `recalculate_gpa(1010, ...)` | 2.80 -> 3.05 | |
| P11 | `tuition_for_student(1001)` and `(1010)` | RWF 2,100,000 and RWF 1,500,000 | |
| P12 | `print_session_summary` | Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1 | |
| P13 | `reset_session`, then `print_session_summary` | All counters 0 | |
| P14 | `registrar_pkg.can_enroll(1010, 103)` from outside | PLS-00302 | |
| P15 | After ROLLBACK | 75 enrollments, no test rows in REGISTRAR_LOG | |

## README Questions

### Question 1 — Why `reg_constants_pkg` has no body, and what must be recompiled if the tuition rate changes
_(Your answer.)_

### Question 2 — When the initialization section runs
_(Your answer, including what you saw on the second call in the same session and in a new session.)_

### Question 3 — `print_session_summary` after the ROLLBACK
_(Your answer: did the counters go back to their earlier values, and why or why not?)_

### Question 4 — Body change vs specification change
_(Your answer.)_

## Lessons Learned

- _(Your own lessons.)_

## Challenges

- _(Problems you actually hit while building and testing, and how you fixed them.)_
