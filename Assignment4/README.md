# Registrar Module (INSY 8311, Assignment 4)

Author: Munana Leslie | ID: 29638
Database: Oracle XE 21c, pluggable database XEPDB1, schema `lecturer`

## How the module is organised

Run the scripts in numeric order on a freshly installed lab database. Staff never touch the tables directly: they call the functions and procedures below.

| Script | Phase | Contents |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `REGISTRAR_LOG` table, `REGISTRAR_LOG_SEQ`, three baseline queries |
| `02_functions.sql` | 1 | `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll` |
| `03_procedures.sql` | 2 | `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa` |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas`, `pr_course_report` |
| `05_registration_day_test.sql` | 4 | One block that simulates Registration Day and ends in ROLLBACK |

How the objects call each other:

- `pr_enroll_student` calls `fn_can_enroll` (which calls `fn_seats_left`), then `fn_student_name` and `pr_log_action`.
- `pr_record_score` calls `pr_round_score`, `fn_letter_grade` and `pr_log_action`.
- `pr_recalculate_gpa` calls `fn_student_average` and `pr_log_action`.
- `pr_recalculate_all_gpas` calls `pr_recalculate_gpa` for each student.
- `pr_course_report` calls `fn_seats_left` and `fn_letter_grade`.

Where each business rule is enforced:

| Rule | Where |
|---|---|
| R1, R2, R3, R4 | `fn_can_enroll` (R3 through `fn_seats_left`) |
| R5 | `pr_record_score` (range check) and `pr_round_score` (rounding) |
| R6 | `fn_letter_grade` |
| R7 | `pr_recalculate_gpa` (with `fn_student_average`) |
| R8 | `pr_log_action`, called by every procedure that changes or rejects something |
| R9 | No function or procedure contains COMMIT or ROLLBACK |

## Design decisions

- **`fn_can_enroll` returns VARCHAR2, not BOOLEAN.** In Oracle 21c, BOOLEAN exists only in PL/SQL, not in SQL. A BOOLEAN function cannot be used in a SELECT: the statement fails with an error such as ORA-06553 (PLS-382, expression is of wrong type). A VARCHAR2 also carries more information: not just yes or no, but the first rule that failed, which `pr_enroll_student` writes straight into the log and the message.
- **One place for each piece of logic.** The seat count lives only in `fn_seats_left`, logging only in `pr_log_action`, rounding only in `pr_round_score`. Other objects call them instead of repeating the SQL.
- **No COMMIT or ROLLBACK inside objects (R9).** The caller decides when to save or undo. That is what lets the Registration Day script run a whole busy day and then ROLLBACK.
- **Functions never change data**, so they can be called from SQL.
- **`%TYPE` everywhere a value comes from a column**, so the code follows the table definitions.
- **Derived, not hardcoded:** the 500-level check reads the first digit of the course code with `REGEXP_SUBSTR`; the seat count is computed; the enrollment id in the test is found with SQL. Thresholds such as 3.0, 25 and 4 are named constants.
- **Check order in `fn_can_enroll`** follows the assignment: student exists, student Active, course exists, not already enrolled, seat available, GPA for 500-level courses. The first failure is returned.
- **Rounding to 0.5** is `ROUND(score * 2) / 2`.
- **`pr_record_score` and `SQL%ROWCOUNT`:** the UPDATE itself tells me whether the enrollment exists, so a missing id is reported without a separate existence check.
- **Error handling** uses only NO_DATA_FOUND, DUP_VAL_ON_INDEX and OTHERS. Problems are reported through the OUT message, not through exceptions.
- **Tests that change data are rolled back.** The GPA tests in script 04 end with ROLLBACK (after each call), so each call starts from the same stored GPAs and so script 05 starts from the original data.

## Results compared with the Phase 0 check

The Phase 0 GPA query only lists students whose stored GPA is more than 0.5 away from the R7 value. `pr_recalculate_all_gpas` changes every GPA that differs at all, so its "changed" count is much larger than the Phase 0 list.

Actual numbers from my run: the Phase 0 check flagged 1 student (1050, stored GPA 3.00 against 3.62 by R7). The default call (`p_min_graded` = 1) changed 50 GPAs and left 0 unchanged. The call with `p_min_graded => 3` changed 6 and left 0 unchanged, because only 6 students have at least three graded courses.

## Known difference in the Phase 4 table

T9 expects "Score saved: 91.2 (A)", but rule R5 rounds every score to the nearest 0.5, so 91.2 is stored as 91.0 and the actual result is "Score saved: 91.0 (A)". This difference comes from the rule, not from a bug.

## Lessons learned

- A function used in SQL cannot return BOOLEAN, so status codes as text are the practical choice.
- Letting the caller own the transaction makes the whole module easy to test.
- Named notation is needed to skip a parameter that has a default, which is why the default call of `pr_recalculate_all_gpas` names its OUT parameters.

## Challenges

- Making the test repeatable: the batch GPA test changes data, so it needs ROLLBACK to keep Phase 4's expected results valid.
- `fn_student_average` already rounds to 2 decimals, so dividing that value by 25 rounds twice. This matches the assignment's expected results, but it could differ by 0.01 some cases.
