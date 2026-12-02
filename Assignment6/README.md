# Assignment 6 (Project): Guarding the Registrar Data - Triggers

- **Student:** Hirwa Elysee
- **Student ID:** 29058
- **Branch:** `29058_HIRWA_Elysee_assignment6`
- **Course:** INSY 8311 - Database Development with PL/SQL

## Prerequisites

Before running anything, make sure you have:

- Oracle Database 21c XE installed and running locally.
- The pluggable database XEPDB1 mounted and accessible.
- Oracle SQL Developer or VS Code (with the Oracle SQL Developer extension).
- Starter tables created and populated using the script from the course starter PDF:
  - STUDENTS (50 rows)
  - COURSES
  - ENROLLMENTS (75 rows)
  - EMPLOYEES
  - DEPARTMENTS
- The Assignment 5 packages installed and VALID: `reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg`, `report_pkg`.

## Database Connection

Open SQL Developer or VS Code and connect using these details:

| Field | Value |
| :--- | :--- |
| Host | localhost |
| Port | 1521 |
| Service Name | XEPDB1 |
| Username | lecturer |
| Password | AUCA2025 |

Test the connection first, then connect.

## How to Run

1. Open your SQL worksheet and navigate to the `Assignment6/` directory.
2. Make sure the active connection points to `XEPDB1` as the `lecturer` user.
3. Enable server output:

   ```sql
   SET SERVEROUTPUT ON SIZE UNLIMITED;
   ```

4. Run the scripts in this order:

   - `01_setup_and_baseline.sql`
   - `02_trg_support_pkg.sql`
   - `03_validation_triggers.sql`
   - `04_audit_cascade_triggers.sql`
   - `05_report_pkg_audit.sql`
   - `06_go_live_test.sql`
   - `07_trigger_management.sql`

**Important:** Run each file **whole** with **Run Script (F5)**, not with Ctrl+Enter or a selection. Some files contain several statements that depend on each other. For example, `05_report_pkg_audit.sql` must create the package specification before its test block can call `audit_report`.

---

## Module Organisation

### 01_setup_and_baseline.sql (Phase 0)

- Creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` (after checking `USER_TABLES` / `USER_SEQUENCES`). The status, score and grade columns use the same data types as ENROLLMENTS. `action` is `CHAR(1)` with a CHECK for `'I'`, `'U'`, `'D'`. `changed_by` defaults to `USER` and `changed_at` to `SYSTIMESTAMP`.
- Contains three baseline queries, run before any trigger exists:
  1. **Grade mismatches:** graded enrollments whose stored grade is not the grade the score gives (the correct grade is calculated with `CASE`).
  2. **Capacity check:** courses with more Active enrollments than `max_students` (`GROUP BY` / `HAVING`).
  3. **Formatting check:** students whose e-mail is not lower case or whose names are not in proper case (`LOWER` / `INITCAP`).

### 02_trg_support_pkg.sql (Phase 1)

- **Error-code constants** (`PLS_INTEGER`): `c_err_invalid_student` (-20101) to `c_err_gpa_too_low` (-20109).
- **Status constants:** `c_status_inactive`, `c_status_suspended`, `c_status_graduated`, `c_status_dropped`. `'Active'` comes from `reg_constants_pkg`.
- **raise_error(p_code, p_detail):** builds the message from the private function `error_text` plus the detail, then calls `RAISE_APPLICATION_ERROR`.
- **set_maintenance_mode(p_on) / is_maintenance_mode:** switch and read the private flag `g_maintenance` (starts as `FALSE`).
- **Test block:** calls `raise_error` with two codes in separate inner blocks and checks `SQLCODE` against the constant. It also checks the maintenance switch and `reg_util_pkg.letter_grade` / `round_score`.

### 03_validation_triggers.sql (Phase 2)

| Trigger | Table | Timing / Level | Events | Rules |
| :--- | :--- | :--- | :--- | :--- |
| trg_students_validate | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| trg_enrollments_before_insert | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| trg_enrollments_score | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| trg_courses_protect | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |

- **trg_students_validate:** `TRIM` + `INITCAP` on the names, `LOWER` on the e-mail, missing status becomes `'Active'`. It rejects an e-mail without `'@'` and a `'.'` after it, or a status that is not one of the four allowed values (-20101).
- **trg_enrollments_before_insert:** fills a missing `enrollment_date` (today) and `status` (`'Active'`). Then it reads the student's status and GPA and the course code, and rejects a student who is not Active (-20102) or a low GPA for a 500-level course (-20109). Unknown students and courses are left to the foreign keys.
- **trg_enrollments_score:** uses `INSERTING`, `UPDATING('GRADE')` and `UPDATING('SCORE')`. It rejects a grade changed without the score (-20105) and a score outside 0-100 (-20104). Otherwise it rounds the score with `reg_util_pkg.round_score` and sets the grade with `reg_util_pkg.letter_grade`.
- **trg_courses_protect:** uses `DELETING` / `UPDATING`. It rejects deleting a course that has enrollments (-20106, instead of ORA-02292), and a `max_students` lower than the Active enrollments (-20107).

### 04_audit_cascade_triggers.sql (Phase 3)

| Trigger | Table | Timing / Level | Events | Rules |
| :--- | :--- | :--- | :--- | :--- |
| trg_enrollments_audit | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| trg_students_status_cascade | STUDENTS | AFTER / row, WHEN | UPDATE OF status | R8 |
| trg_enrollments_capacity | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| trg_enrollments_maintenance | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

- **trg_enrollments_audit:** one `ENROLLMENT_AUDIT` row per changed enrollment, with action `'I'`, `'U'` or `'D'` and the old and new status, score and grade.
- **trg_students_status_cascade:** `WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')`. Sets the student's Active enrollments to `'Dropped'` and prints `SQL%ROWCOUNT`.
- **trg_enrollments_capacity:** after the statement, one `GROUP BY` / `HAVING` query looks for a course over capacity and raises -20103 naming the course. The whole statement is undone.
- **trg_enrollments_maintenance:** raises -20108 when `trg_support_pkg.is_maintenance_mode` is TRUE.
- **README question 1 experiment:** a temporary row trigger `trg_r4_row_experiment` with the R4 check, tested with `INSERT ... SELECT`, then dropped.

### 05_report_pkg_audit.sql (Phase 4)

Re-creates `report_pkg` from Assignment 5 (spec and body) with the new public procedure **audit_report(p_since TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP))**:

- an explicit outer cursor (OPEN / FETCH / CLOSE) over the distinct enrollments that have audit rows since `p_since`
- an inner cursor with the parameter `p_enrollment_id`, processed with a cursor FOR loop, over the audit rows in the order they happened
- one line per change (action, score, grade, status when it changed, user and time), and at the end the number of inserts, updates and deletes counted with `CASE`

### 06_go_live_test.sql (Phase 5.1)

- Plain SQL only (`INSERT`, `UPDATE`, `DELETE`), with no `registrar_pkg` calls.
- Each test G1 to G16 is in its own inner block. A test that expects an error compares `SQLCODE` with the `trg_support_pkg` constant and prints `PASS`, or `FAIL` with `SQLERRM`.
- IDs are found with SQL. The G5 enrollment id is taken with `RETURNING ... INTO`, and the counts before the test are read at the start.
- G17 counts the audit rows of this run by action, then `report_pkg.audit_report` prints the run.
- After `ROLLBACK`, G18 compares the counts with the values read at the start.

### 07_trigger_management.sql (Phase 5.2)

- Lists all triggers from `USER_TRIGGERS` (table, type, triggering event, status).
- Disables `trg_enrollments_audit`, runs `UPDATE enrollments SET score = score WHERE enrollment_id = 1`, shows that no audit row was written, rolls back and enables the trigger again.
- Shows that every trigger and `trg_support_pkg` are VALID and ENABLED.
- Runs the three Phase 0 baseline queries again.

---

## How the Triggers Work Together

```
                       trg_support_pkg
        (error codes, raise_error, maintenance mode, statuses)
                              ^
                              | used by every trigger
                              |
STUDENTS                      |                 COURSES
  trg_students_validate (BEFORE row)              trg_courses_protect (BEFORE row)
  trg_students_status_cascade (AFTER row) ---+        reads ENROLLMENTS
                                             |
                    UPDATE status='Dropped'  v
ENROLLMENTS
  trg_enrollments_maintenance (BEFORE statement)
  trg_enrollments_before_insert (BEFORE row)  -> reads STUDENTS, COURSES
  trg_enrollments_score (BEFORE row)          -> reg_util_pkg.round_score / letter_grade
  trg_enrollments_audit (AFTER row)           -> writes ENROLLMENT_AUDIT
  trg_enrollments_capacity (AFTER statement)  -> reads ENROLLMENTS, COURSES
```

- Every error goes through `trg_support_pkg.raise_error`, so all messages have the same format and no trigger types an error number.
- The cascade trigger on STUDENTS updates ENROLLMENTS, so the maintenance, audit and capacity triggers fire for the dropped enrollments as well. That's why test G7 also appears in the audit report (`status Active -> Dropped`).
- No row-level trigger reads its own table. Rules that need other rows of ENROLLMENTS (R4) are in a statement-level trigger, and `trg_courses_protect` counts from ENROLLMENTS instead of calling `reg_util_pkg.seats_left`, which reads COURSES.

### Firing Order for an INSERT on ENROLLMENTS

1. **BEFORE statement:** `trg_enrollments_maintenance` (stops everything if maintenance mode is on)
2. **For each row:**
   1. **BEFORE row:** `trg_enrollments_before_insert` (R2, R3, R11) and `trg_enrollments_score` (R5). Oracle does not guarantee which of these two runs first unless `FOLLOWS` is used. In my design they do not depend on each other.
   2. The row is written and the constraints are checked (primary key, unique, foreign keys, CHECK).
   3. **AFTER row:** `trg_enrollments_audit` (R7)
3. **AFTER statement:** `trg_enrollments_capacity` (R4). If a course is over capacity, the whole statement and its audit rows are undone.

---

## Design Decisions

### 1. One Package for All Errors

`trg_support_pkg` holds the error codes and the only call to `RAISE_APPLICATION_ERROR`. The message text comes from a private function, so every error looks the same: `ORA-201xx: <standard text>: <detail>`.

### 2. Reusing the Assignment 5 Packages

The triggers use `reg_util_pkg.round_score` and `letter_grade` and the constants from `reg_constants_pkg` (`'Active'`, score range, 500-level and minimum GPA), so the rules are still defined in one place. The only literal `'Active'` is in the `WHEN` clause of the cascade trigger, because a `WHEN` clause is plain SQL and cannot read package constants.

### 3. Avoiding the Mutating-Table Error

Row-level triggers only read other tables. The capacity rule (R4) is checked once, after the statement, in a statement-level trigger.

### 4. Maintenance Mode as a Private Flag

The flag is a private package variable, so it can only be changed through `set_maintenance_mode`. It lives in session memory, so it only affects the session that switched it on.

### 5. No COMMIT or ROLLBACK in Triggers

Triggers and the procedures they call never commit or roll back. When a trigger raises an error, Oracle undoes only the failing statement. The Go-Live test can continue in the same transaction and ends with one `ROLLBACK`.

### 6. Trigger Management Kept Out of the Test

`ALTER TRIGGER` is DDL. It is only in `07_trigger_management.sql`, which runs after the Go-Live test.

---

## Phase 0 Baseline Results

| Query | Rows before the triggers (01) | Rows at the end (07) |
| :--- | :--- | :--- |
| Grade mismatches | <img src="./assets/1.png"/> | <img src="./assets/22.png"/> |
| Capacity check | <img src="./assets/2.png"/> | <img src="./assets/23.png"/> |
| Formatting check | <img src="./assets/3.png"/> | <img src="./assets/24.png"/> |

Before creating any triggers, the baseline queries confirmed that the starter dataset had 13 graded enrollments whose stored letter grades did not match the score-derived grades under rule R5, 0 courses exceeding `max_students` (an empty result, which is valid for the capacity check), and 0 student records with mixed-case email addresses or unformatted names. Because `06_go_live_test.sql` executes a `ROLLBACK` at the end of the test transaction and the `UPDATE` in `07_trigger_management.sql` is also rolled back, re-running the baseline queries at the end of `07_trigger_management.sql` returns the exact same counts (13, 0, and 0), proving that the starter tables were restored cleanly to their initial state.

---

## Go-Live Test: Actual vs Expected

| Test | Statement | Expected result | Actual result |
| :--- | :--- | :--- | :--- |
| G1 | UPDATE enrollments SET score = score WHERE score IS NOT NULL | 71 rows updated; grade-mismatch query returns 0 rows | <img src="./assets/4.png"/> |
| G2 | INSERT student ' jane ' / ' DOE' / 'Jane.Doe@Email.com', no status | Jane / Doe / jane.doe@email.com / Active | <img src="./assets/5.png"/> |
| G3 | INSERT student with e-mail 'jane.doe-at-email' | -20101 (invalid student) | <img src="./assets/6.png"/> |
| G4 | UPDATE student 1001 SET status = 'Expelled' | -20101 (invalid student) | <img src="./assets/7.png"/> |
| G5 | INSERT enrollment 1010 / 103, no date or status | Inserted with today's date and status Active | <img src="./assets/8.png"/> |
| G6 | INSERT enrollment 1016 / 110 | -20109 (GPA too low) | <img src="./assets/9.png"/>|
| G7 | UPDATE student 1049 SET status = 'Suspended' | 1 enrollment set to Dropped | <img src="./assets/10.png"/> |
| G8 | INSERT enrollment 1049 / 105 | -20102 (student not active) | <img src="./assets/11.png"/>|
| G9 | UPDATE course 115 SET max_students = 3 | Allowed (3 Active enrollments) | <img src="./assets/12.png"/> |
| G10 | INSERT enrollment 1020 / 115 | -20103 (course full); insert undone |<img src="./assets/13.png"/> |
| G11 | UPDATE course 115 SET max_students = 2 | -20107 (capacity too low) |<img src="./assets/14.png"/> |
| G12 | UPDATE the G5 enrollment SET score = 87.3 | Stored as 87.5, grade B | <img src="./assets/15.png"/> |
| G13 | UPDATE enrollment 5 SET score = 105 | -20104 (invalid score) |<img src="./assets/16.png"/> |
| G14 | UPDATE enrollment 5 SET grade = 'A' | -20105 (grade change) |<img src="./assets/17.png"/> |
| G15 | DELETE course 101 | -20106 (course in use) |<img src="./assets/18.png"/> |
| G16 | Maintenance mode on, DELETE enrollment 75, mode off | -20108 (maintenance mode) | <img src="./assets/19.png"/> |
| G17 | Count ENROLLMENT_AUDIT rows by action for this run | I = 1, U = 73, D = 0 | <img src="./assets/20.png"/>|
| G18 | After ROLLBACK | 75 enrollments, 50 students, course 115 back to 35 seats, no audit rows | <img src="./assets/21.png"/>|

---

## README Questions

### Question 1: The Capacity Check (R4) in a Row-Level Trigger

A row-level trigger can't query the table it belongs to while that table is being changed. During the statement, the table is "mutating": some rows are changed and others aren't yet. That's why the experiment gave ORA-04091. A single-row INSERT ... VALUES is a special case that Oracle allows, which is why the test needed INSERT ... SELECT. A statement-level AFTER trigger runs once, after the whole statement has finished, so the table is consistent and it can be queried safely.

<img src="./assets/26.png"/>

### Question 2: ALTER TRIGGER Is DDL

Every DDL statement in Oracle does an implicit COMMIT before (and after) it runs. If you ran `ALTER TRIGGER` in the middle of the Go-Live test, everything the test had done so far would be committed permanently. The final `ROLLBACK` would then have nothing to undo, and G18 would fail with test data left in the tables.

<img src="./assets/25.png" />

### Question 3: Checks in registrar_pkg That Became Redundant

`can_enroll` checks STUDENT NOT ACTIVE (R3), COURSE FULL (R4) and GPA TOO LOW (R11). The triggers now enforce all three. Whether to keep them is your call, but think about this:

The package checks give a friendly 'Rejected: ...' message through the OUT parameter and write an ENROLL_REJECTED log row.
A trigger error stops the statement with an exception instead.


---
