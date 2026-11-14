# Assignment 4: The AUCA Registrar Module
## Names and ID
JURU Jean Lionel
20251SEN182

## Directory setup

| File | Phase | What it does |
|------|-------|--------------|
| `01_setup_and_baseline.sql` | 0 | Creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, then runs the three baseline queries |
| `02_functions.sql` | 1 | Five functions and one SELECT that uses all of them |
| `03_procedures.sql` | 2 | Holds a set of procedures |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas` and `pr_course_report` with their calls |
| `05_registration_day_test.sql` | 4 | The Registration Day test, one transaction that ends with ROLLBACK |
| `20251SEN182_JURU_Jean_Lionel_assignment4.pdf` | | Report with the test table and screenshots |

## Exxecution sequence

Run the files in order, from 01 to 05, with F5 in SQL Developer. `01` can be run again, because it drops the old log table and sequence first. `05` ends with ROLLBACK, so it can also be run again with the same results.

No function or procedure commits or rolls back (rule R9). The calling script decides. The test scripts in Phase 3 and Phase 4 use ROLLBACK so the real data stays as it was.

## Why fn_can_enroll returns VARCHAR2 and not BOOLEAN

`BOOLEAN` is a PL/SQL type only. The SQL engine of Oracle does not know it, so a function that returns BOOLEAN cannot be used inside a SELECT statement. If I wrote something like `select fn_can_enroll(1010, 103) from dual` with a BOOLEAN function, Oracle would refuse it with an error like `ORA-00902: invalid datatype`.

A VARCHAR2 result works in both places. It can be used in SQL (the proof SELECT in `02_functions.sql` calls `fn_can_enroll` for 10 rows). It also gives more information than true or false: `'OK'` or the exact reason why the enrollment is refused. `pr_enroll_student` uses that reason in the log and in the message.

## Phase 3 numbers compared with the Phase 0 GPA check

- **Phase 0 GPA check:** it only shows students whose stored GPA is more than 0.5 away from the rule R7 GPA. It returned 1 student: 1050 Xander Morris (stored 3, R7 gives 3.62).
- **Phase 3, default call (`p_min_graded` = 1):** 50 GPAs changed and 0 stayed the same. The procedure updates any difference, even a small one like 0.01, so it changed far more students than the check, which only looks at gaps bigger than 0.5. It means the stored GPA of every one of the 50 Active students was a little different from the R7 value. Student 1050 from Phase 0 is one of the 50.
- **Phase 3, named call (`p_min_graded => 3`):** 6 changed and 0 unchanged. Only students with at least 3 graded courses are recalculated, so the number is much smaller. The other 44 students have fewer than 3 graded courses and are skipped.
- Both calls were followed by ROLLBACK, so the stored GPAs were not kept. The log showed 50 and 6 `GPA_UPDATE` rows, the same as the "changed" numbers.

## Notes

- Rule R4 uses the first digit of the number in the course code (CS501 has a 5, so it is a 500-level course). Students with a GPA below 3.0 are refused.
- Scores are rounded to the nearest 0.5 by `pr_round_score` (87.3 becomes 87.5).
- `pr_recalculate_gpa` uses `fn_student_average` as the task asks. The GPA is the average divided by 25, rounded to 2 decimals, and never above 4.00.
- In the Registration Day test, T1 prints `CS202` because course id 103 has the course code CS202. The course id and the course code are different things.
- `FN_SQUARE` shows in the USER_OBJECTS check of Step 6. It is a function from an earlier exercise in the same schema, not part of this module. It is VALID.
- Every enrollment, rejected enrollment, score change and GPA change is written to `REGISTRAR_LOG` through `pr_log_action` (rule R8). The columns `logged_by` and `logged_at` fill themselves with USER and SYSDATE.

## Lessons learned

- fn_can_enroll has to return VARCHAR2 and not BOOLEAN, because a BOOLEAN functioncannot becalled inside a SELECT. 
- The enrollment id for student 1010 in course 103 is found with a SELECT in the test, not typed, because it depends on the sequence. 
- Both batch GPA calls were followed by ROLLBACK so the stored GPAs stayed the same for theRegistration Day test.
