# INSY 8311 – Assignment 4: The AUCA Registrar Module

**Student:** Qketzia Mpole (ID 29027)

## What is in this folder

The project is split into the five scripts required by the assignment, in the order they must be run:

| File | Phase | What it does |
| --- | --- | --- |
| `01_setup_and_baseline.sql` | 0 | Drops and creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, then runs the three baseline queries (capacity, GPA check, waiting for grades). |
| `02_functions.sql` | 1 | Creates the five helper functions and runs one `SELECT` that calls all of them on real rows. |
| `03_procedures.sql` | 2 | Creates the seven procedures and a short anonymous block that shows `pr_round_score` changing 87.3 into 87.5. |
| `04_batch_and_reports.sql` | 3 | Calls `pr_recalculate_all_gpas` twice (default and `p_min_graded => 3`) and `pr_course_report` three times (positional, named, and no argument). |
| `05_registration_day_test.sql` | 4 | The full Registration Day simulation: test conditions, seven enrollment requests, four score attempts, two GPA recalculations, a report, the log/object verification and the final `ROLLBACK`. |

## How to run it

1. Connect as `lecturer` to `XEPDB1` in SQL Developer. The lab schema must already contain the usual 50 students, 15 courses and 75 enrollments, because the Phase 4 script uses the exact IDs from the assignment (1010, 1016, 1030, 1049, course 115, and so on).
2. Run the files in numerical order, each one as a script (F5). Every file starts with `SET SERVEROUTPUT ON`.
3. Read the output in the **Script Output** panel. `04_batch_and_reports.sql` and `05_registration_day_test.sql` finish with `ROLLBACK`, so the tables are back to their original state after each run.

The only comments in the SQL files are the object header comments that the assignment requires. I did not add any other comments.

## How the module is organised

I kept the three layers separate instead of putting everything into one big script.

- **The log table** is the base of the module. `REGISTRAR_LOG` records every action, and `pr_log_action` is the only procedure that inserts into it. The other procedures call it, so the `logged_by` and `logged_at` defaults are always filled in by Oracle and the log format stays consistent.
- **The helper functions** do the small calculations: letter grade, student name, free seats, average score and the enrollment decision. They only read data. I did not put any `INSERT`, `UPDATE` or `DELETE` in a function.
- **The core procedures** do the work. `pr_enroll_student` asks `fn_can_enroll` for a decision before it inserts anything. `pr_record_score` uses `pr_round_score` and `fn_letter_grade` instead of repeating the same `CASE` and rounding logic. `pr_recalculate_gpa` uses `fn_student_average`.
- **The batch and report procedures** are built on top of the same helpers. `pr_recalculate_all_gpas` is a cursor `FOR` loop that calls `pr_recalculate_gpa`, and `pr_course_report` uses an explicit outer cursor for the courses and a parameterised inner cursor for the enrollments.

Reusing the objects was deliberate. The assignment says that duplicated logic loses marks, and it also made testing easier: once `fn_seats_left` was correct, both `fn_can_enroll` and `pr_course_report` were correct.

## Design decisions

### Why `fn_can_enroll` returns `VARCHAR2` instead of `BOOLEAN`

SQL does not have a `BOOLEAN` data type. PL/SQL has one, but a function that returns `BOOLEAN` cannot be called from a `SELECT` statement, because the SQL engine has no way to represent a Boolean column. If I wrote `SELECT fn_can_enroll(1010, 103) FROM dual`, Oracle would reject it because the expression is of a type that SQL cannot handle. The function would only be usable inside PL/SQL, not in SQL, and the assignment asks us to prove that the functions work inside SQL.

Returning `VARCHAR2` also gives the caller the exact reason, not just yes/no: `'STUDENT NOT FOUND'`, `'STUDENT NOT ACTIVE'`, `'COURSE NOT FOUND'`, `'ALREADY ENROLLED'`, `'COURSE FULL'`, `'GPA TOO LOW'` or `'OK'`. `pr_enroll_student` can put that text straight into the log and into `p_message`, which is exactly what the assignment asks for.

### The order of the checks in `fn_can_enroll`

The checks are in the order given in the assignment, and the order matters. If I checked "already enrolled" before checking that the course exists, a request for a course that does not exist could come back as "ALREADY ENROLLED" for the wrong reason. I also check the student first, then the course, before looking at the enrollment table, so a missing student or course is reported correctly even when there are no enrollment rows at all.

For R4 I take the digits out of the course code with `REGEXP_SUBSTR` and look at the first digit. That means `CS501` is treated as a 500-level course but `CS201` is not. I did not hardcode a list of course IDs.

### Empty courses and `fn_seats_left`

`fn_seats_left` uses a `LEFT JOIN` from `COURSES` to `ENROLLMENTS` and only counts rows whose status is `'Active'`. A course with no enrollments still returns one row, so the function returns `max_students` instead of `NULL`. This is also why the capacity overview in Phase 0 shows every course.

### `pr_record_score` and `SQL%ROWCOUNT`

The assignment asks us to use `SQL%ROWCOUNT` to detect an enrollment ID that does not exist. My first version selected the enrollment into variables and expected `NO_DATA_FOUND`, but that is not what happens when the row is missing inside a scalar subquery: the variables simply become `NULL` and no exception is raised. The final version still reads the student ID, course ID and old score with scalar subqueries, but it relies on `SQL%ROWCOUNT` after the `UPDATE`. If the update touches zero rows, the procedure logs `SCORE_REJECTED` with "Enrollment ... not found" and returns without pretending that a score was saved. This is also why the test for enrollment 9999 works.

The score range is checked before the update, so a score of 105 never reaches the `UPDATE` and the old score is left alone.

### `pr_recalculate_gpa` when there is nothing to recalculate

If `fn_student_average` returns `NULL` (the student has no graded course), the procedure sets both `p_old_gpa` and `p_new_gpa` to the current stored GPA and returns. Nothing is updated and nothing is logged. This follows R7: the GPA is only recalculated when there is at least one graded course. It also means a student with no grades does not get a fake GPA of 0.

The GPA formula is `ROUND(LEAST(average / 25, 4), 2)`. The `LEAST` is needed because a very high average could otherwise produce a value above 4.00, and R7 says the GPA can never be above 4.00.

### `pr_recalculate_all_gpas`

The cursor only reads `Active` students. For each one, the procedure counts the graded courses and only calls `pr_recalculate_gpa` when that count is at least `p_min_graded`. Students below the threshold are skipped completely, not counted as "unchanged". I did this because the parameter is meant to filter which students are processed, not to say that the skipped students are already correct.

The `p_changed` / `p_unchanged` counters compare the old and new GPA after the call. A student whose stored GPA was `NULL` and now has a value counts as changed. A student whose GPA is exactly the same after rounding counts as unchanged.

### `pr_course_report`

The report uses an explicit outer cursor with `OPEN`, `FETCH`, `CLOSE` and an inner cursor with `p_course_id` as a parameter. The grade distribution is counted with a `CASE` inside the inner loop. The department total is accumulated in variables and printed after the outer loop. I used `RPAD` and `LPAD` so the columns line up, and I added `SET LINESIZE 220` and `SET PAGESIZE 100` to the script so the longer lines do not wrap in SQL Developer.

If the department has no courses, the procedure still prints a total line with zero courses and `n/a` for the average. That seemed better than printing nothing at all.

### Transaction control

There is no `COMMIT` or `ROLLBACK` inside any function or procedure (R9). The only `ROLLBACK` statements are in the anonymous test blocks in `04` and `05`, which are the callers, so the caller decides whether the work is kept. In `04` I used a savepoint before the first batch call and rolled back to it before the second call, so the second run starts from the same GPA values as the first. The final `ROLLBACK` clears everything.

## Phase 0 versus Phase 3 GPA counts

This comparison is the part I had to think about the most.

The Phase 0 GPA check only lists students whose stored GPA differs from the R7 calculation by **more than 0.5**. On my dataset it found **1 student**:

| Student | Stored GPA | Calculated GPA | Difference |
| --- | --- | --- | --- |
| 1023 | 3.00 | 3.60 | 0.60 |

The Phase 3 batch with the default `p_min_graded = 1` reported **11 changed, 0 unchanged**. That is not a contradiction. The batch recalculates every Active student who has at least one graded course, and it counts a change even if the difference is only 0.01. In my data all 11 students with at least one grade had a stored GPA that was not exactly equal to the calculated value, so all 11 changed. Student 1023 is one of those 11; the other 10 differ by 0.5 or less and therefore did not appear in the Phase 0 check. The Phase 0 query answers "who is badly out of date?", while the batch answers "who would be updated if we recalculated everyone?".

With `p_min_graded => 3`, the result was **7 changed, 0 unchanged**. Only 7 of the 11 graded students have at least three graded courses. The other 4 were skipped, so the number of changed rows dropped from 11 to 7. The `unchanged` count is 0 in both runs because none of the processed students already had exactly the calculated GPA. If one had, it would have been counted as unchanged.

So the three numbers are consistent: 1 student has a difference above 0.5, 11 students have any difference at all, and 7 of those 11 have enough graded courses to be processed with the stricter threshold.

## Test results

I ran the Phase 4 script and got the expected result for every test:

| Test | Request | Actual result |
| --- | --- | --- |
| T1 | Enroll 1010 in 103 | `Enrolled: Student10 Test in MATH101` |
| T2 | Enroll 1001 in 101 | `Rejected: ALREADY ENROLLED` |
| T3 | Enroll 1016 in 110 | `Rejected: GPA TOO LOW` |
| T4 | Enroll 1049 in 104 | `Rejected: STUDENT NOT ACTIVE` |
| T5 | Enroll 1020 in 115 | `Rejected: COURSE FULL` |
| T6 | Enroll 9999 in 101 | `Rejected: STUDENT NOT FOUND` |
| T7 | Enroll 1030 in 999 | `Rejected: COURSE NOT FOUND` |
| T8 | Score 87.3 for 1010 in 103 | `Score saved: 87.5 (B)` |
| T9 | Score 91.2 for enrollment 3 | `Score saved: 91 (A)` |
| T10 | Score 105 for enrollment 5 | `Rejected: score must be between 0 and 100` |
| T11 | Score 80 for enrollment 9999 | `Rejected: enrollment not found` |
| T12 | Recalculate GPA of 1001 | `3.80 -> 3.57` |
| T13 | Recalculate GPA of 1010 | `2.80 -> 3.05` |
| T14 | Log rows for this run | `ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2, GPA_UPDATE 2` |
| T15 | After rollback | `75 enrollments, 0 test log rows` |

All 12 objects were reported as `VALID`, and the final query showed no invalid objects.

## A note about my test environment

When I started this assignment, my `LECTURER` schema had been reset to the small five-student sample from `create_tables.sql`, so the Phase 4 IDs (1010, 1016, 1030, 1049, course 115, and so on) did not exist. To test the script properly I loaded the full 50-student / 15-course / 75-enrollment dataset into a separate schema called `A4TEST` and ran all five scripts there in order. The code is exactly the same; only the connection changes. If the scripts are run as `lecturer` with the full lab dataset, the output should be the same.

## Report files

The draft PDF is `29027_qketzia_mpole_assignment4.pdf`. The editable ODT, DOCX and HTML copies are in `report_source/`, together with a short `HOW_TO_FINALIZE.md` that explains how to replace the output boxes with SQL Developer screenshots and export the final PDF.

## Lessons learned

The biggest lesson was that SQL and PL/SQL are not the same language. A `BOOLEAN` function feels natural in PL/SQL, but it cannot be selected from SQL. Returning a `VARCHAR2` was not just a workaround; it made the function more useful because the caller gets the reason as well as the decision.

I also learned to be careful with `%TYPE`. Using `students.gpa%TYPE`, `enrollments.score%TYPE` and so on means the variables follow the table definitions. If the column changes from `NUMBER(3,2)` to something else, the code still compiles and behaves correctly.

Parameter modes were another thing I had to practise. `IN` parameters are read-only, `OUT` parameters start as `NULL` inside the procedure, and `IN OUT` parameters keep the value that was passed in. `pr_round_score` is the clearest example: the same variable goes in as 87.3 and comes back as 87.5. Named notation (`p_min_graded => 3`, `p_department => 'English'`) also made the test calls much easier to read.

Finally, I learned that testing is not just running the happy path. Most of the work went into the edge cases: a student who does not exist, a course that does not exist, a suspended student, a full course, a duplicate enrollment, a score above 100 and an enrollment ID that does not exist. The rollback at the end of Phase 4 was also a good check that the module does not leave half-finished work behind.

## Challenges

The first challenge was the missing lab data, which I explained above. I did not want to change the `LECTURER` tables, so I built a separate test schema with the same structure and the full dataset.

The second challenge was the order of the rules in `fn_can_enroll`. It is easy to write the checks in a different order and still get "an answer", but the assignment expects the first rule that fails, in a specific order. I had to test each rejection separately to make sure the right message came back.

The third challenge was `pr_record_score` for a non-existent enrollment. I expected `NO_DATA_FOUND`, but the scalar subqueries returned `NULL` instead. Using `SQL%ROWCOUNT` after the `UPDATE` fixed it.

The fourth challenge was the report layout. The first version wrapped in SQL Developer because the lines were longer than the default `LINESIZE`. I added `SET LINESIZE 220` and `SET PAGESIZE 100`, and used `RPAD`/`LPAD` so the columns stay aligned even when the course names have different lengths.

The last challenge was keeping the functions pure. It is tempting to let a function write to the log, but the assignment says functions must not change data, so all logging had to stay in the procedures. That separation made the code easier to reason about: the functions answer questions, and the procedures make changes.
