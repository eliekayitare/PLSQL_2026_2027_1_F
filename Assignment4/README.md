# Assignment 4: Registrar Module

Student: Nyange Arnold | ID: 23094
Branch: 23094_nyange_arnold_assignment4

This is my solution for the Registrar Module. The idea is that the
Registrar's Office should not have to edit tables by hand. Instead it calls
a small set of stored functions and procedures, and these objects apply the
university rules (R1 to R9) on their own. Every change the module makes is
also written to one audit table, `REGISTRAR_LOG`.

## Files and run order

The files are numbered because they have to run in order on a fresh lab
database.

| File | Phase | What is in it |
| --- | --- | --- |
| `01_setup_and_baseline.sql` | 0 | Creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, then runs the three baseline queries: capacity overview, GPA check, and students waiting for grades. |
| `02_functions.sql` | 1 | The five helper functions (`fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll`) and one SELECT that calls all of them on real rows. |
| `03_procedures.sql` | 2 | The core procedures (`pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa`) plus short test blocks. |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas` and `pr_course_report`, with the positional, named and default-argument calls that were asked for. |
| `05_registration_day_test.sql` | 4 | The Registration Day test: setup, seven enrollment requests, four scores, two GPA recalculations, the report, checks, and a final `ROLLBACK`. |

## How to run it

Open the files in SQL Developer in the order 01, 02, 03, 04, 05 and run each
one as a script (F5). `DBMS_OUTPUT` is already switched on at the top of
every file. The scripts can be run again: the setup file drops the log
objects first if they exist, and every test that changes data ends with a
rollback.

## Design choices and why

- **`fn_can_enroll` returns VARCHAR2, not BOOLEAN.** Oracle SQL has no
  BOOLEAN column type, and a PL/SQL BOOLEAN cannot be used in a SQL
  statement. If the function returned BOOLEAN it could not be called from a
  SELECT list at all (ORA-00902). A VARCHAR2 works in SQL, and it can also
  say which rule failed instead of only yes or no.
- **All logging goes through `pr_log_action`.** This is the only place that
  inserts into `REGISTRAR_LOG`. That way the action values always match the
  CHECK constraint and the log format stays the same everywhere (R8).
- **The rules are checked in the order the specification gives them.** In
  `fn_can_enroll`: student exists, student is Active (R1), course exists,
  not already enrolled (R2), seats left (R3), then GPA for 500-level
  courses (R4). Since `fn_can_enroll` calls `fn_seats_left`, the seat
  calculation is written only once.
- **The 500-level check is derived, not hardcoded.** It pulls the digits
  out of `course_code` with `regexp_replace` instead of listing course ids.
  Seats left are always recomputed from the current Active enrollments.
- **The functions are read-only (R9).** None of the five helpers changes
  data, which is what allows them to be used inside SQL statements.
- **No COMMIT or ROLLBACK inside the objects (R9).** The caller decides
  whether to save or undo the work. This is the reason the Registration Day
  test can run again with the same results: it ends with one rollback.
- **`%TYPE` is used for every parameter and variable that holds a column
  value**, for example `p_student_id IN students.student_id%TYPE`, so the
  code follows the real table definitions.
- **GPA is built from reusable parts.** `pr_recalculate_gpa` calls
  `fn_student_average` (R7), divides by 25, rounds to 2 decimals and caps
  the result at 4.00. If the student has nothing graded, both OUT
  parameters keep the current GPA and nothing is changed or logged.
- **`pr_record_score` finds a missing enrollment with `SQL%ROWCOUNT`.**
  After the UPDATE, a count of 0 means that enrollment id does not exist,
  so the attempt is logged as `SCORE_REJECTED` instead of being stored.
- **The grade distribution in `pr_course_report` uses a CASE statement**
  inside the inner cursor loop, as the task asks. Seats left still come from
  `fn_seats_left`.

## Testing and results

I ran every script in order against XEPDB1. The last statement of each test
that changes data is a rollback, so the baseline stays the same and the
scripts can be run again.

### GPA comparison with Phase 0

The Phase 0 GPA check found exactly one student whose stored GPA is more
than 0.5 away from the R7 value: student 1050 has 3.00 stored while R7 gives
3.62, a difference of 0.62.

- `pr_recalculate_all_gpas` with the default `p_min_graded = 1` gave
  **50 changed, 0 unchanged**. All 50 Active students have at least one
  graded course. Only student 1050 is off by more than 0.5, but every
  stored GPA differs a little from the recomputed value.
- `pr_recalculate_all_gpas(p_min_graded => 3)` gave **6 changed,
  0 unchanged**. Only six Active students have three or more graded
  courses, so only those six qualify.

The two results fit together: the baseline query only flags differences
above 0.5, while the batch procedure rewrites every GPA that is not exactly
correct. The small differences are real, but only one of them is larger
than 0.5.

### Registration Day test

All fifteen expected results came out exactly as listed in the assignment:

- T1 enrolled 1010 in CS202. T2 to T7 were rejected with ALREADY ENROLLED,
  GPA TOO LOW, STUDENT NOT ACTIVE, COURSE FULL, STUDENT NOT FOUND and
  COURSE NOT FOUND.
- T8 saved 87.5 (B) for 87.3. T9 saved 91 (A) for 91.2. T10 rejected 105 as
  out of range. T11 rejected enrollment 9999 as not found.
- T12 recalculated 1001 from 3.80 to 3.57. T13 recalculated 1010 from 2.80
  to 3.05.
- T14 log rows: ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2,
  GPA_UPDATE 2.
- T15 after rollback: 75 enrollments and no log rows from the test.

The Phase 1 proof SELECT also showed the functions working inside SQL. For
example, `fn_seats_left` returned 15 for CS202, and `fn_can_enroll` returned
ALREADY ENROLLED for a student who already had that course.

## Problems I ran into

- **`ROLLBACK` inside a block.** My first version of the batch test put
  `rollback;` inside the anonymous block, and it would not compile. I moved
  it outside the block.
- **Leftover invalid objects.** The Step 6 check first listed invalid
  objects left over from earlier practice work. I filtered the query to the
  module's own objects (`FN_%` and `PR_%`) so it proves that every object
  built in this project is VALID.
- **Getting the GPA numbers right.** 1001 only goes from 3.80 to 3.57 after
  the new score of 91 is added in the same transaction. Recomputing before
  T9 would have given 3.54, so the order of the steps mattered.
- **A course that is exactly full.** Course 115 has `max_students` set to 3
  and already has three Active enrollments, so `fn_seats_left` returns 0.
  The enrollment has to be rejected with COURSE FULL.
- **Keeping the screenshots honest.** I re-ran the scripts after every
  change so the report screenshots match the final code.

## What I learned

- A function that returns BOOLEAN cannot be used in SQL. Functions used
  from SELECT statements need SQL types like VARCHAR2 or NUMBER.
- Transaction control has to be done by the caller, outside the PL/SQL
  block. COMMIT and ROLLBACK cannot be written inside the procedure.
- `SQL%ROWCOUNT` after an UPDATE is a clean way to find out whether the row
  really existed.
- Rounding to the nearest 0.5 is `round(value * 2) / 2`, not plain
  `round(value)`.
- Named notation is needed to skip a defaulted first parameter when the OUT
  parameters after it are supplied by name.
- Writing the audit insert once, in `pr_log_action`, makes every procedure
  consistent and the log easy to check.
