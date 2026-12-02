# Assignment 6 (Project): Guarding the Registrar Data – Triggers — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Course:** INSY 8311 Database Development with PL/SQL
- **Branch:** `28820_lorie_altessa_uganje_assignment6`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer extension for VS Code (Oracle SQL Developer desktop also works)

## Files

The project is split into seven scripts that must be run in order.

| File | Phase | What it creates |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `enrollment_audit` table and `enrollment_audit_seq` (only when missing), three baseline queries |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg` — nine error-code constants, `raise_error`, `set_maintenance_mode`, `is_maintenance_mode`, and its test block |
| `03_validation_triggers.sql` | 2 | Four BEFORE row triggers: `trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect` |
| `04_audit_cascade_triggers.sql` | 3 | `trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, `trg_enrollments_maintenance` |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` from Assignment 5 re-created with the new procedure `audit_report` |
| `06_go_live_test.sql` | 5 | Go-Live test G1–G18 with plain SQL in one transaction; all changes are rolled back at the end |
| `07_trigger_management.sql` | 5 | Trigger list, disable / enable test of the audit trigger, status check, baseline queries again |
| `README.md` | — | This file |
| `28820_lorie_altessa_uganje_assignment6.pdf` | — | Report: code of every object, test screenshots, completed Go-Live table |

## How the Triggers Work Together

The rules are enforced by eight triggers and one support package. The triggers reuse `reg_constants_pkg` and `reg_util_pkg` from Assignment 5, and every error goes through `trg_support_pkg.raise_error` with one of its `c_err_` constants. No trigger contains a COMMIT or ROLLBACK.

| Trigger | Table | Timing / level | Events | Rules |
|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row, with WHEN | UPDATE OF status | R8 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

| Package | Public elements | Private elements | Uses |
|---|---|---|---|
| `trg_support_pkg` | Nine `c_err_` constants (-20101 to -20109), status constants (`c_status_inactive`, `c_status_suspended`, `c_status_graduated`, `c_status_dropped`), audit action constants (`c_audit_insert`, `c_audit_update`, `c_audit_delete`), `raise_error`, `set_maintenance_mode`, `is_maintenance_mode` | `error_text` (standard message per code), `g_maintenance` (the R10 flag, starts as FALSE) | — |
| `report_pkg` | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report`, `audit_report` (new) | — | `reg_constants_pkg`, `reg_util_pkg`, `trg_support_pkg` |

How they connect:

- A change to a student's status from Active to anything else fires `trg_students_status_cascade`, whose UPDATE on ENROLLMENTS fires the ENROLLMENTS triggers in turn (maintenance check, one audit row per dropped enrollment, capacity check).
- `trg_enrollments_audit` runs AFTER the BEFORE triggers, so the audit rows hold the rounded score and the derived grade that are really stored.
- Only the statement-level `trg_enrollments_capacity` reads ENROLLMENTS. The row-level triggers on ENROLLMENTS only read STUDENTS and COURSES, and `trg_courses_protect` only reads ENROLLMENTS, so no row trigger reads its own table (no ORA-04091).

### Firing order for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` — BEFORE statement: rejects the statement if maintenance mode is on (R10).
2. `trg_enrollments_before_insert` — BEFORE row: fills a missing date and status, then checks the student is Active and the GPA for 500-level courses (R2, R3, R11).
3. `trg_enrollments_score` — BEFORE row, declared with FOLLOWS `trg_enrollments_before_insert`: rounds the score and sets the grade (R5).
4. The row is inserted and the constraints (primary key, unique, foreign keys) are checked.
5. `trg_enrollments_audit` — AFTER row: writes an 'I' row to ENROLLMENT_AUDIT (R7).
6. `trg_enrollments_capacity` — AFTER statement: checks that no course is over max_students (R4). If one is, the whole statement is undone.

## How to Run the Code

### Step 1 — Install the requirements
1. Install **Oracle Database 21c XE** and make sure the database service is running.
2. Install **VS Code** with the **Oracle SQL Developer extension** (or install Oracle SQL Developer desktop).

### Step 2 — Get the files
Clone the class repository (https://github.com/eliekayitare/PLSQL_2026_2027_1_F) and check out the branch `28820_lorie_altessa_uganje_assignment6`. The SQL files are in the `Assignment6/` folder.

### Step 3 — Connect to the database

| Setting | Value |
|---|---|
| Hostname | `localhost` |
| Port | `1521` |
| Service name | `XEPDB1` |
| Username / Password | `lecturer` (the user that owns the course tables) |

Click **Test**, then **Connect**.

### Step 4 — Make sure the tables and the Assignment 5 packages exist
The scripts **do not create** the course tables. Run the class setup script first. In my database it gives:

| Table | Rows |
|---|---|
| `STUDENTS` | 50 |
| `COURSES` | 15 |
| `ENROLLMENTS` | 70 |
| `EMPLOYEES` | 40 |
| `DEPARTMENTS` | 6 |

The assignment expects 75 enrollments; my database has 70, of which 66 are graded (the assignment expects 71).

The triggers use the Assignment 5 packages `reg_constants_pkg`, `reg_util_pkg` and `report_pkg`. On a fresh database, run the Assignment 5 scripts `02` to `05` first.

### Step 5 — Run the code
Open each script and press **F5** (Run Script), in this order: `01` → `02` → `03` → `04` → `05` → `06` → `07`.

Notes:

- Use **F5**, not Ctrl + Enter, and make sure nothing is highlighted, so the whole script runs. `06` and `07` use a `VARIABLE` bind variable that only works in script mode.
- `SET SERVEROUTPUT ON` is at the top of each script, so `DBMS_OUTPUT` messages appear in the Script Output tab.
- Run `07` only after `06`: `ALTER TRIGGER` is DDL and commits any open transaction.

### Step 6 — What changes the data

| Script | What it changes | Can it be rerun? |
|---|---|---|
| 01 | Creates `enrollment_audit` and `enrollment_audit_seq` only when missing; existing ones are kept. | Yes |
| 02 | Creates the package. The test block only raises and catches errors. | Yes |
| 03–04 | Create or replace the triggers. No data is changed. | Yes |
| 05 | Re-creates `report_pkg`. The test updates one score, prints the report, then `ROLLBACK`. | Yes |
| 06 | G1–G16 change data in one transaction; `ROLLBACK` undoes all of it, including the audit rows. | Yes, same results every time |
| 07 | Disables and enables the audit trigger (DDL). The test update is rolled back. | Yes |

After everything has run, the course tables are exactly as they were at the start. Only the new table, the package and the eight triggers remain. Sequences are not rolled back, so `enrollment_seq` and `enrollment_audit_seq` move forward after each test run.

**To start over**, run the class setup script again, then the Assignment 5 scripts `02`–`05`, then these scripts again.

## Phase 0 Baseline

Run on my database before any trigger existed:

| Query | Rows returned |
|---|---|
| Grade mismatches | 13 |
| Capacity check | 0 (no course has more Active enrollments than max_students) |
| Formatting check | 0 (every e-mail is lower case and every name is in proper case) |

_(Fill in after running 07: the row counts of the same three queries at the end of the project.)_

## Go-Live Test Results (Phase 5)

Run of `06_go_live_test.sql` on my database:

| Test | Statement (plain SQL) | Expected result | Actual result |
|---|---|---|---|
| G1 | UPDATE enrollments SET score = score WHERE score IS NOT NULL | 71 rows updated; grade-mismatch query returns 0 rows | |
| G2 | INSERT student ' jane ', ' DOE', 'Jane.Doe@Email.com', no status | Stored as Jane / Doe / jane.doe@email.com / Active | |
| G3 | INSERT student with e-mail 'jane.doe-at-email' | -20101 (invalid student) | |
| G4 | UPDATE student 1001 SET status = 'Expelled' | -20101 (invalid student) | |
| G5 | INSERT enrollment: student 1010, course 103, no date or status | Inserted with today's date and status Active | |
| G6 | INSERT enrollment: student 1016, course 110 | -20109 (GPA too low) | |
| G7 | UPDATE student 1049 SET status = 'Suspended' | 1 enrollment set to Dropped | |
| G8 | INSERT enrollment: student 1049, course 105 | -20102 (student not active) | |
| G9 | UPDATE course 115 SET max_students = 3 | Allowed (3 Active enrollments) | |
| G10 | INSERT enrollment: student 1020, course 115 | -20103 (course full); insert undone | |
| G11 | UPDATE course 115 SET max_students = 2 | -20107 (capacity too low) | |
| G12 | UPDATE the G5 enrollment SET score = 87.3 | Stored as 87.5, grade B | |
| G13 | UPDATE enrollment 5 SET score = 105 | -20104 (invalid score) | |
| G14 | UPDATE enrollment 5 SET grade = 'A' | -20105 (grade change) | |
| G15 | DELETE course 101 | -20106 (course in use) | |
| G16 | Maintenance mode on, DELETE enrollment 75, maintenance mode off | -20108 (maintenance mode) | |
| G17 | Count ENROLLMENT_AUDIT rows by action for this run | I = 1, U = 73, D = 0 | |
| G18 | After ROLLBACK | 75 enrollments, 50 students, course 115 back to 35 seats, no audit rows | |

> **Note on G1, G17 and G18:** my database has 70 enrollments (66 graded) instead of 75 (71 graded), so G1 should update 66 rows, G17 should show U = 68 (66 from G1, 1 from G7, 1 from G12), and G18 should show 70 enrollments. _(Confirm against your run.)_

## Trigger Management (Phase 5.2)

_(Fill in after running 07: trigger list and status, result of the disable / enable test, and the baseline counts.)_

## README Questions

### Question 1 (Phase 3) — The capacity check inside `trg_enrollments_before_insert`
_(Your answer: the error from the INSERT ... SELECT test, what it means, and why the statement-level trigger solves it.)_

### Question 2 (Phase 5) — ALTER TRIGGER is DDL
_(Your answer: what it does to uncommitted changes, and why trigger management is kept out of the Go-Live test.)_

### Question 3 (Phase 5) — Redundant checks in `registrar_pkg`
_(Your answer: which checks for R3, R4 and R11 are now redundant, and whether you would keep or remove them.)_

## Design Decisions

_(Your own explanation of the choices you made.)_

## Lessons Learned

- _(Your own lessons.)_

## Challenges

- _(Problems you hit while building and testing, and how you fixed them.)_
