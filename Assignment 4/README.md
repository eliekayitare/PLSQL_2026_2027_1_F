# AUCA Registrar Module — Assignment 4

**Author:** HIRWA KAYIHURA Kevin | ID: 29019  
**Course:** PL/SQL Programming  
**Schema:** lecturer @ XEPDB1

---

## How the module is organised

The module is split into five scripts that must be run in order.

| Script                         | Phase | What it creates                                                                                                        |
| ------------------------------ | ----- | ---------------------------------------------------------------------------------------------------------------------- |
| `01_setup_and_baseline.sql`    | 0     | `registrar_log` table, `registrar_log_seq` sequence, three baseline queries                                            |
| `02_functions.sql`             | 1     | Five read-only functions: `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll` |
| `03_procedures.sql`            | 2     | Five procedures: `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa`       |
| `04_batch_and_reports.sql`     | 3     | Two procedures: `pr_recalculate_all_gpas`, `pr_course_report`                                                          |
| `05_registration_day_test.sql` | 4     | One transaction test script.  all changes are rolled back at the end                                                   |

Every object is standalone in the `lecturer` schema. Procedures never COMMIT or ROLLBACK; the calling script decides. Functions never change data, so they can be called from SQL.

The dependency chain is:

- `fn_can_enroll` calls `fn_seats_left`
- `pr_enroll_student` calls `fn_can_enroll`, `fn_student_name`, `pr_log_action`
- `pr_record_score` calls `pr_round_score`, `fn_letter_grade`, `pr_log_action`
- `pr_recalculate_gpa` calls `fn_student_average`, `pr_log_action`
- `pr_recalculate_all_gpas` calls `pr_recalculate_gpa`
- `pr_course_report` calls `fn_seats_left`, `fn_letter_grade`

---

## Design decisions

### Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN

Oracle SQL does not support the PL/SQL BOOLEAN datatype. If `fn_can_enroll` returned BOOLEAN, it could only be called from a PL/SQL block, never from a plain SQL SELECT. For example, this would raise ORA-06552:

```sql
-- this fails: boolean cannot be used in sql
select fn_can_enroll(1001, 101) from dual;
```

By returning VARCHAR2, the function works from both SQL and PL/SQL. It also carries the specific rejection reason (e.g. `'GPA TOO LOW'`), which is more useful than a true/false value. The caller reads the message and decides what to do.

### How pr_record_score detects a missing enrollment

The procedure first tries to read the old score with a SELECT INTO inside its own BEGIN/EXCEPTION block. If the enrollment does not exist, no_data_found sets the variables to null. The procedure then runs the UPDATE anyway. After the UPDATE, `sql%rowcount = 0` means the row was not found, and the SCORE_REJECTED log entry is written. This avoids duplicating the existence check and keeps the control flow simple.

### Rounding to nearest 0.5

`pr_round_score` uses `round(p_score * 2) / 2`. Multiplying by 2 makes each 0.5 step become a whole number, Oracle's built-in ROUND rounds to the nearest integer, then dividing by 2 brings it back. For example: 87.3 × 2 = 174.6, which rounds to 175, then 175 / 2 = 87.5.

### Grade distribution counted in the inner loop, not from the stored grade column

The starter data has 13 enrollments where the stored grade column does not match the score under R6. `pr_course_report` counts grades by calling `fn_letter_grade(score)` on each row inside the cursor loop, so the report always reflects the correct rule-based grade, not the possibly stale stored value.

---

## Phase 0 baseline vs Phase 3 batch GPA comparison

**Phase 0 GPA check** (actual run on starter data):  
1 row — Xander Morris (student 1050): stored GPA 3.00, R7 formula gives 3.62, difference 0.62.  
The query only surfaces students whose stored GPA differs by **more than 0.5** from the formula value.

**Phase 3 batch** (actual run on starter data, rolled back after each call):

- `p_min_graded = 1` (default): **changed = 50, unchanged = 0**
- `p_min_graded => 3`: **changed = 6, unchanged = 0**

The Phase 0 check shows only the most extreme change (1050 at 0.62). The Phase 3 batch shows that all 50 active students with at least one graded course had a GPA that did not match the formula — their stored GPAs had never been recalculated. After running the batch, every student's GPA is in sync with their actual scores. The six students with three or more graded courses (1001, 1002, 1004, 1005, 1006, 1008) are the only ones processed when the threshold is raised to 3.

---

## Lessons learned

- Reusing functions inside procedures (`fn_can_enroll` inside `pr_enroll_student`, `fn_seats_left` inside `fn_can_enroll` and `pr_course_report`) keeps the logic consistent and avoids repeating the same checks. If a rule changes in one place, every procedure that calls it picks up the change automatically.
- `sql%rowcount` after an UPDATE is cleaner than a separate SELECT to check if a row exists before updating. It avoids the extra round trip and keeps the code shorter.
- Rolling back between the two `pr_recalculate_all_gpas` test calls is essential. Without a rollback between calls, the second call would find GPAs already updated and report unchanged = N instead of changed = N.
- SQL\*Plus treats a blank line inside a SQL statement as a statement terminator. Queries that work fine in SQL Developer can fail in sqlplus if there is an empty line in the middle of a SELECT. As this happened to me a lot of times, when switching back and forth from vs code to sqldeveloper.

---

## Challenges faced

- **Check constraint and log action strings**: an early version of `pr_enroll_student` logged `'Enroll'` (mixed case) instead of `'ENROLL'`. The INSERT into `registrar_log` failed until the constraint violation was traced. The fix was to make sure every `pr_log_action` call uses the exact uppercase string from the constraint.
- **GPA no-graded-course branch**: `pr_recalculate_gpa` originally set only `p_old_gpa` in the no-data branch and left `p_new_gpa` null. The calling procedure in Phase 4 then printed null instead of the current GPA. Fixed by explicitly assigning `p_new_gpa := v_old_gpa` in that branch.
- **NVL type mismatch**: using `nvl(v_old_gpa, 'none')` raised ORA-06502 because `v_old_gpa` is NUMBER and `'none'` is VARCHAR2. The fix was `nvl(to_char(v_old_gpa, 'fm0.00'), 'none')`, which converts the number to a string first.
- **T7 COURSE NOT FOUND**: an early version of `pr_enroll_student` placed the `SELECT course_code` before the `IF v_answer = 'OK'` check. When course 999 did not exist, `fn_can_enroll` returned `'COURSE NOT FOUND'` correctly, but the subsequent SELECT raised `no_data_found` before the message could be returned. Moving the SELECT inside the `'OK'` branch fixed it.
