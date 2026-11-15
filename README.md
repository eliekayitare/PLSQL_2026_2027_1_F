# Assignment 4: The AUCA Registrar Module

**Name:** Umunyehirwe Jehovah Jireh Amina
** ID:** 20251SEN247
## Contents of this folder

| File | Phase | Purpose |
|------|-------|---------|
| `01_setup_and_baseline.sql` | 0 | Creates the `REGISTRAR_LOG` table and the `REGISTRAR_LOG_SEQ` sequence, then runs the three baseline queries |
| `02_functions.sql` | 1 | Defines five functions and includes one SELECT statement that calls all of them |
| `03_procedures.sql` | 2 | Defines `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score` and `pr_recalculate_gpa` |
| `04_batch_and_reports.sql` | 3 | Defines `pr_recalculate_all_gpas` and `pr_course_report`, and calls both |
| `05_registration_day_test.sql` | 4 | The Registration Day test, run as a single transaction that finishes with ROLLBACK |
| `20251SEN247_Umunyehirwe_Jehovah_Jireh_Amina_assignment4.pdf` | | The report, containing the test table and screenshots |

## How to run

Execute the scripts in numeric order, from 01 to 05, using F5 in SQL Developer. Script `01` can safely be run again, because it first drops the existing log table and sequence. Script `05` finishes with ROLLBACK, so it can also be repeated and gives the same results (only the log IDs differ, since a sequence is not rolled back).

Following rule R9, no function or procedure issues a COMMIT or a ROLLBACK. The calling script makes that decision. The test scripts for Phase 3 and Phase 4 end with ROLLBACK so the real data stays unchanged.

## Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN

`BOOLEAN` exists only in PL/SQL. Before Oracle 23ai, the SQL engine had no BOOLEAN type, so a function that returns BOOLEAN cannot be called inside a SELECT statement. For example, `select fn_can_enroll(1010, 103) from dual` would be refused by Oracle with an error if the function returned BOOLEAN.

A VARCHAR2 return value works in both SQL and PL/SQL. The proof SELECT in `02_functions.sql` calls `fn_can_enroll` for 10 rows. VARCHAR2 also carries more information than true or false: it returns `'OK'`, or the exact reason the enrollment is refused. `pr_enroll_student` uses that reason in the log entry and in its message.

## Phase 3 results compared with the Phase 0 GPA check

- **Phase 0 GPA check:** It lists only students whose stored GPA differs from the rule R7 GPA by more than 0.5. It returned 1 student: 1050 Xander Morris (stored 3, R7 gives 3.62).
- **Phase 3, default call (`p_min_graded` = 1):** 50 GPAs changed and 0 stayed the same. The procedure updates every difference, even one as small as 0.01, so it affected far more students than the check, which only sees gaps larger than 0.5. This means all 50 Active students had a stored GPA that was slightly different from the R7 value. Student 1050 from Phase 0 is one of these 50.
- **Phase 3, named call (`p_min_graded => 3`):** 6 changed and 0 unchanged. Only students with at least 3 graded courses are recalculated, so the number is much smaller. The other 44 students have fewer than 3 graded courses and are skipped.
- Both calls were followed by ROLLBACK, so the stored GPAs were not kept. Before the ROLLBACK, the log contained 50 and 6 `GPA_UPDATE` rows, matching the "changed" counts.

## Notes

- Rule R4 takes the first digit of the number in the course code to find the course level (CS501 starts with 5, so it is a 500-level course). Students with a GPA below 3.0 are refused enrollment in 500-level courses.
- `pr_round_score` rounds scores to the nearest 0.5 (87.3 becomes 87.5).
- As the task requires, `pr_recalculate_gpa` uses `fn_student_average`. The GPA is the average divided by 25, rounded to 2 decimals, and capped at 4.00.
- In the Registration Day test, T1 prints `CS202` because course id 103 has the course code CS202. The course id and the course code are two different values.
- `FN_SQUARE` appears in the USER_OBJECTS check in Step 6. It comes from an earlier exercise in the same schema and is not part of this module. Its status is VALID.
- Every enrollment, rejected enrollment, score change and GPA change is recorded in `REGISTRAR_LOG` through `pr_log_action` (rule R8). The `logged_by` and `logged_at` columns fill themselves automatically with USER and SYSDATE.
