# AUCA Registrar Module (Assignment 4, INSY 8311)

**Author:** Isingizwe Hugue Christopher
**ID:** 28541

This is a set of stored functions and procedures that the Registrar's Office calls instead of editing the tables by hand. All the rules (R1 to R9) are applied inside the database, and every change is written to `REGISTRAR_LOG`.

## Scripts

| # | Script | Phase | Contents |
|---|--------|-------|----------|
| 1 | `01_setup_and_baseline.sql` | Phase 0 | Creates the `REGISTRAR_LOG` table and `REGISTRAR_LOG_SEQ`, plus three baseline queries. |
| 2 | `02_functions.sql` | Phase 1 | `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll`, and some SQL queries to prove they work. |
| 3 | `03_procedures.sql` | Phase 2 | `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa`. |
| 4 | `04_batch_and_reports.sql` | Phase 3 | `pr_recalculate_all_gpas` and `pr_course_report`, with tests. |
| 5 | `05_registration_day_test.sql` | Phase 4 | The Registration Day integration test. It ends with a `ROLLBACK`. |

## How objects use one another

- `pr_enroll_student` uses `fn_can_enroll`, which uses `fn_seats_left`. It also calls `pr_log_action`.
- `pr_record_score` uses `fn_letter_grade` and `pr_round_score`, and calls `pr_log_action`.
- `pr_recalculate_gpa` uses `fn_student_average` and calls `pr_log_action`.
- `pr_recalculate_all_gpas` calls `pr_recalculate_gpa`.
- `pr_course_report` uses `fn_seats_left` and `fn_letter_grade`.

Functions never change data, so they can be used inside SQL. Procedures change data and log it, but none of them does `COMMIT` or `ROLLBACK` (R9). The caller decides that.

## Design decisions

- **`fn_can_enroll` returns `VARCHAR2`, not `BOOLEAN`.** The function needs to say why an enrollment fails, because that reason is logged and shown to the user, and a `BOOLEAN` can only say yes or no. Also, before Oracle 23ai a `BOOLEAN` can't be used in a `SELECT`. I tested this on my own database with a small function that returns `BOOLEAN`, and `SELECT fn_bool_test FROM dual` gave `ORA-00902: invalid datatype`. So it couldn't have been tested with `SELECT ... FROM students`. `VARCHAR2` works in both SQL and PL/SQL.
- **NULL GPA in R4** is treated as 0, so a student with no GPA can't enter a 500-level course.
- **R2** counts any existing enrollment row for that student and course, not only Active ones.
- **Order of checks.** The checks in `fn_can_enroll` are in the same order as the specification. The capacity check reuses `fn_seats_left` so the logic isn't written twice.
- **Old values in `pr_record_score`.** The procedure reads the old values first using `MAX(...)`, which returns `NULL` instead of raising `NO_DATA_FOUND`. This way the log can store both the old and the new score. A missing enrollment is still detected with `SQL%ROWCOUNT`, as required.
- **Rounding to 0.5** is `ROUND(score * 2) / 2`, so 87.3 becomes 87.5 and 91.2 becomes 91.
- **GPA calculation** uses `fn_student_average` (already rounded to 2 decimals), divided by 25, rounded to 2 decimals and capped with `LEAST(..., 4)`. Because of the double rounding, it can sometimes differ by 0.01 from the unrounded Phase 0 query.
- **`pr_course_report`** only counts Active enrollments, to match the capacity rule. The grade distribution is counted with a `CASE` on `fn_letter_grade`.
- **Repeatable tests.** The Phase 3 tests roll back after each call, so Phase 4 starts from the original data and its expected GPA changes (3.80 to 3.57 and 2.80 to 3.05) are still visible.
- **Logging.** `pr_log_action` writes `USER` and `SYSDATE` explicitly (R8). If a score is rejected because the enrollment doesn't exist, it is logged with `NULL` student and course, since they can't be known.

## Phase 3 compared with the Phase 0 GPA check

- The Phase 0 GPA check returned 1 student (1050, stored 3.00, R7 value 3.62).
- `pr_recalculate_all_gpas` with the default: changed = 50, unchanged = 0.
- `pr_recalculate_all_gpas(p_min_graded => 3)`: changed = 6, unchanged = 0.

The Phase 0 query only shows students whose stored GPA differs from the R7 value by more than 0.5, so it only lists student 1050. The procedure updates any difference. The stored GPAs are rounded to 1 decimal (for example 3.8) while R7 gives 2 decimals (3.57), so almost every student differs a little and nearly every GPA changes.

The totals match the students who qualify: 50 Active students have at least one graded course, and only 6 have at least three. Every qualifying student changes, so unchanged is 0 in both runs. Only the changed count drops when `p_min_graded` is 3.

## Lessons learned

- Reusing small functions (`fn_seats_left`, `fn_letter_grade`) keeps each rule in one place.
- Parameter modes matter: `IN OUT` for rounding, `OUT` for messages and GPAs.
- Leaving `COMMIT` and `ROLLBACK` to the caller makes the module easy to test and re-run.
- Named notation is needed when an optional parameter is skipped but later `OUT` parameters are used.

## Challenges

- Getting the exact message formats right (for example "Score saved: 91 (A)" without the `.0`).
- Handling an unknown enrollment ID while still logging the old and new scores.
- Keeping Phase 3 and Phase 4 repeatable without polluting the data (rollbacks).
- Avoiding division by zero and missing courses in the capacity query (`LEFT JOIN` and `NULLIF`).

## Git

Branch: 28541_isingizwe_hugue_christopher_assignment4
