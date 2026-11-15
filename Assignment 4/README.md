# Assignment 4 (Project): The AUCA Registrar Module — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Course:** INSY 8311 Database Development with PL/SQL
- **Branch:** `28820_lorie_altessa_uganje_assignment4`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer extension for VS Code (Oracle SQL Developer desktop also works)

## Files

The module is split into five scripts that must be run in order.

| File | Phase | What it creates |
|---|---|---|
| `00_setup_and_baseline.sql` | 0 | `registrar_log` table, `registrar_log_seq` sequence, three baseline queries |
| `01_functions.sql` | 1 | Five read-only functions: `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll` |
| `02_procedures.sql` | 2 | Five procedures: `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa` |
| `03_batch_and_reports.sql` | 3 | Two procedures: `pr_recalculate_all_gpas`, `pr_course_report` |
| `04_registration_day_test.sql` | 4 | One transaction test script (T1–T15); all changes are rolled back at the end |
| `28820_Lorie_Altessa_UGANJE_Assignment4.sql` | 0–4 | All phases combined into one file in run order |
| `README.md` | — | This file |

## How the Module Is Organised

Every object is a standalone function or procedure in the `lecturer` schema (no packages). Procedures never `COMMIT` or `ROLLBACK` (R9); the calling script decides. Functions never change data, so they can be called from SQL.

| Object | Type | Parameters | Rules | Uses |
|---|---|---|---|---|
| `fn_letter_grade` | Function | `p_score IN` | R6 | — |
| `fn_student_name` | Function | `p_student_id IN` | — | — |
| `fn_seats_left` | Function | `p_course_id IN` | R3 | — |
| `fn_student_average` | Function | `p_student_id IN` | R7 | — |
| `fn_can_enroll` | Function | `p_student_id IN, p_course_id IN` | R1–R4 | `fn_seats_left` |
| `pr_log_action` | Procedure | `p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL` | R8 | `registrar_log_seq` |
| `pr_round_score` | Procedure | `p_score IN OUT` | R5 | — |
| `pr_enroll_student` | Procedure | `p_student_id IN, p_course_id IN, p_message OUT` | R1–R4, R8 | `fn_can_enroll`, `fn_student_name`, `pr_log_action` |
| `pr_record_score` | Procedure | `p_enrollment_id IN, p_score IN, p_message OUT` | R5, R6, R8 | `pr_round_score`, `fn_letter_grade`, `pr_log_action` |
| `pr_recalculate_gpa` | Procedure | `p_student_id IN, p_old_gpa OUT, p_new_gpa OUT` | R7, R8 | `fn_student_average`, `pr_log_action` |
| `pr_recalculate_all_gpas` | Procedure | `p_min_graded IN DEFAULT 1, p_changed OUT, p_unchanged OUT` | R7, R8 | `pr_recalculate_gpa` |
| `pr_course_report` | Procedure | `p_department IN DEFAULT NULL` | R3, R6 | `fn_seats_left`, `fn_letter_grade` |

The dependency chain is:

- `fn_can_enroll` calls `fn_seats_left`
- `pr_enroll_student` calls `fn_can_enroll`, `fn_student_name`, `pr_log_action`
- `pr_record_score` calls `pr_round_score`, `fn_letter_grade`, `pr_log_action`
- `pr_recalculate_gpa` calls `fn_student_average`, `pr_log_action`
- `pr_recalculate_all_gpas` calls `pr_recalculate_gpa`
- `pr_course_report` calls `fn_seats_left`, `fn_letter_grade`

## How to Run the Code

### Step 1 — Install the requirements
1. Install **Oracle Database 21c XE** and make sure the database service is running.
2. Install **VS Code** with the **Oracle SQL Developer extension** (or install Oracle SQL Developer desktop).

### Step 2 — Get the files
```bash
git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
cd PLSQL_2026_2027_1_F
git checkout 28820_lorie_altessa_uganje_assignment4
```
The SQL files are in the `Assignment 4/` folder.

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

Check that the setup worked:
```sql
SELECT COUNT(*) FROM students;     -- expected 50
SELECT COUNT(*) FROM enrollments;  -- 70 in my database
SELECT sequence_name FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';  -- must return 1 row
```

### Step 5 — Run the code
Choose one of these:
- **Five scripts:** open each one and press **F5** (Run Script), in this order: `00` → `01` → `02` → `03` → `04`.
- **One file:** open `28820_Lorie_Altessa_UGANJE_Assignment4.sql` and press **F5**. The phases run from top to bottom in the right order (Phase 0 → Phase 4).

Notes:

- Use **F5**, not Ctrl + Enter. The scripts have many statements and PL/SQL blocks ending with `/`, and Phase 4 uses a `VARIABLE` bind variable that only works in script mode.
- `SET SERVEROUTPUT ON` is at the top of each script, so `DBMS_OUTPUT` messages appear in the Script Output tab.

### Step 6 — What changes the data

| Phase | What it changes | Can it be rerun? |
|---|---|---|
| 0 | Drops (only if it exists) and recreates `registrar_log` and `registrar_log_seq`. This is DDL, so Oracle commits it automatically. | Yes |
| 1 | Only creates functions. Nothing is changed by the test SELECTs. | Yes |
| 2 | The test block enrolls, scores and recalculates, then `ROLLBACK` undoes it. | Yes |
| 3 | `pr_recalculate_all_gpas` is called twice; each call is followed by `ROLLBACK`. The reports only read data. | Yes |
| 4 | Steps 1–5 change data in one transaction; Step 7 runs `ROLLBACK`. | Yes, same results every time |

After everything has run, the course tables are exactly as they were at the start. Only the new objects and the (empty) `registrar_log` remain.

**To start over**, run the class setup script again, then run the scripts again.

### Step 7 — Results of the Registration Day test (Phase 4)

| Test | Request | Result |
|---|---|---|
| T1 | Enroll 1010 in 103 | Enrolled: Jack Anderson in CS202 |
| T2 | Enroll 1001 in 101 | Rejected: ALREADY ENROLLED |
| T3 | Enroll 1016 in 110 | Rejected: GPA TOO LOW |
| T4 | Enroll 1049 in 104 | Rejected: STUDENT NOT ACTIVE |
| T5 | Enroll 1020 in 115 | Rejected: COURSE FULL |
| T6 | Enroll 9999 in 101 | Rejected: STUDENT NOT FOUND |
| T7 | Enroll 1030 in 999 | Rejected: COURSE NOT FOUND |
| T8 | Score 87.3 for 1010 in 103 | Score saved: 87.5 (B) |
| T9 | Score 91.2 for enrollment 3 | Score saved: 91 (A) |
| T10 | Score 105 for enrollment 5 | Rejected, score unchanged |
| T11 | Score 80 for enrollment 9999 | Rejected, enrollment not found |
| T12 | Recalculate GPA of 1001 | 3.80 -> 3.57 |
| T13 | Recalculate GPA of 1010 | 2.80 -> 3.50 |
| T14 | Log rows for this run | ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2, GPA_UPDATE 2 (13 rows) |
| T15 | After ROLLBACK | 70 enrollments, no test rows in the log |

> **Note on T13:** in my database student 1010 has no other graded course, so after T8 the only graded score is 87.5 and the GPA is 87.5 / 25 = 3.50.

## Design Decisions

### Why `fn_can_enroll` returns VARCHAR2 instead of BOOLEAN
Oracle SQL does not support the PL/SQL BOOLEAN datatype in this version (21c). If `fn_can_enroll` returned BOOLEAN, it could only be called from a PL/SQL block, never from a plain SQL SELECT. On my 21c XE database a BOOLEAN function used in a SELECT fails with:

```
ORA-00902: invalid datatype
```

By returning VARCHAR2, the function works from both SQL and PL/SQL. It also carries the specific rejection reason (e.g. `'GPA TOO LOW'`), which is more useful than a true/false value. The caller reads the message and decides what to do, and `pr_enroll_student` writes the same text into the log.

### How `pr_record_score` detects a missing enrollment
The procedure first tries to read the old score with a SELECT INTO inside its own BEGIN/EXCEPTION block. If the enrollment does not exist, `no_data_found` sets the variables to null. After the range check, the procedure runs the UPDATE anyway. After the UPDATE, `sql%rowcount = 0` means the row was not found, and the `SCORE_REJECTED` log entry is written. This avoids duplicating the existence check and keeps the control flow simple.

### Rounding to nearest 0.5
`pr_round_score` uses `round(p_score * 2) / 2`. Multiplying by 2 makes each 0.5 step become a whole number, Oracle's built-in ROUND rounds to the nearest integer, then dividing by 2 brings it back. For example: 87.3 × 2 = 174.6, which rounds to 175, then 175 / 2 = 87.5.

### Grade distribution counted in the inner loop, not from the stored grade column
The starter data has 13 enrollments where the stored grade column does not match the score under R6. `pr_course_report` counts grades by calling `fn_letter_grade(score)` on each row inside the cursor loop, so the report always reflects the correct rule-based grade, not the possibly stale stored value. The courses are sorted by department, so each department gets its own total line when the report runs for all departments.

## Phase 3 vs Phase 0 GPA Check

**Phase 0 GPA check** (actual run on starter data): 1 row — Xander Morris (student 1050): stored GPA 3.00, R7 formula gives 3.62, difference 0.62. The query only shows students whose stored GPA differs by **more than 0.5** from the formula value.

**Phase 3 batch** (actual run on starter data, rolled back after each call):

| Call | Changed | Unchanged |
|---|---|---|
| `p_min_graded = 1` (default) | 47 | 0 |
| `p_min_graded => 3` | 5 | 0 |

The Phase 0 check shows only the most extreme difference (1050 at 0.62). The Phase 3 batch shows that all 47 active students with at least one graded course (the other 3 active students have no graded course, so they are skipped) had a stored GPA that did not exactly match the formula — their GPAs had never been recalculated, even if most were within 0.5. The five students with three or more graded courses (1001, 1002, 1005, 1006, 1008) are the only ones processed when the threshold is raised to 3. Because each call is rolled back, the stored GPAs are unchanged after the test.

## Lessons Learned

- Reusing functions inside procedures (`fn_can_enroll` inside `pr_enroll_student`, `fn_seats_left` inside `fn_can_enroll` and `pr_course_report`) keeps the logic consistent and avoids repeating the same checks. If a rule changes in one place, every procedure that calls it picks up the change automatically.
- `sql%rowcount` after an UPDATE is cleaner than a separate SELECT to check if a row exists before updating. It avoids the extra query and keeps the code shorter.
- Rolling back between the two `pr_recalculate_all_gpas` test calls is essential. Without a rollback between calls, the second call would find GPAs already updated and report unchanged = N instead of changed = N.
- By default SQL\*Plus treats a blank line inside a SQL statement as the end of that statement, so the statement is not run. Queries that work fine in SQL Developer can fail in SQL\*Plus if there is an empty line in the middle of a SELECT (`SET SQLBLANKLINES ON` allows blank lines). This happened to me a lot of times when switching back and forth between VS Code and SQL Developer.

## Challenges

- **Check constraint and log action strings:** an early version of `pr_enroll_student` logged `'Enroll'` (mixed case) instead of `'ENROLL'`. The INSERT into `registrar_log` failed until the constraint violation was traced. The fix was to make sure every `pr_log_action` call uses the exact uppercase string from the constraint.
- **GPA no-graded-course branch:** `pr_recalculate_gpa` originally set only `p_old_gpa` in the no-data branch and left `p_new_gpa` null. The calling procedure in Phase 4 then printed null instead of the current GPA. Fixed by explicitly assigning `p_new_gpa := v_old_gpa` in that branch.
- **NVL type mismatch:** using `nvl(v_old_gpa, 'none')` raised ORA-06502 because `v_old_gpa` is NUMBER and `'none'` is VARCHAR2. The fix was `nvl(to_char(v_old_gpa, 'fm0.00'), 'none')`, which converts the number to a string first.
- **T7 COURSE NOT FOUND:** an early version of `pr_enroll_student` placed the `SELECT course_code` before the `IF v_answer = 'OK'` check. When course 999 did not exist, `fn_can_enroll` returned `'COURSE NOT FOUND'` correctly, but the following SELECT raised `no_data_found` before the message could be returned. Moving the SELECT inside the `'OK'` branch fixed it.
