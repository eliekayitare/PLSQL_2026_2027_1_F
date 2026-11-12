Names:MBABAZI KEZA Fidelis
ID:20251SEN178

THE README REPORT.

 1. What this project is

The Registrar's Office used to change enrollments and grades by hand with
UPDATE and INSERT statements, which led to double enrollments, full courses
being overfilled, impossible scores and no record of who changed what. For
this project I built a set of stored functions and procedures that apply the
university rules (R1 to R9) every time and write every action to a log ta


2. How the module is organised

| File | Phase | What it contains |
|------|-------|------------------|
| 01_setup_and_baseline.sql | 0 | REGISTRAR_LOG table, REGISTRAR_LOG_SEQ, and three baseline queries |
| 02_functions.sql | 1 | fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll |
| 03_procedures.sql | 2 | pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa |
| 04_batch_and_reports.sql | 3 | pr_recalculate_all_gpas and pr_course_report (cursors) |
| 05_registration_day_test.sql | 4 | The Registration Day test, ending with ROLLBACK |

The scripts must be run in the order of their numbers. The functions are the
building blocks: the procedures call them instead of repeating their logic.
For example, pr_enroll_student calls fn_can_enroll, which calls fn_seats_left,
and every procedure writes to the log through pr_log_action.

3. Design decisions

Why fn_can_enroll returns VARCHAR2 and not BOOLEAN.
[Write this in your own words. Points to cover: it returns the exact reason
for a rejection ('COURSE FULL', 'GPA TOO LOW', ...), and that text goes
straight into the log and into the message. Also: a BOOLEAN exists only in
PL/SQL, so a SELECT cannot call a function that returns BOOLEAN. I tried it
with a small test function and got this error: [paste your real error].]

Functions never change data. This lets them be used inside SELECT
statements, as I showed at the end of 02_functions.sql.

No COMMIT or ROLLBACK inside the module (R9).The caller decides whether
to save or undo. That is why the Registration Day test can end with ROLLBACK
and be run again with the same results.

One logging procedure. Every procedure writes to REGISTRAR_LOG through
pr_log_action, so the user and the time are recorded in exactly one place
(they come from the column defaults USER and SYSDATE).

Scores are rounded after validation. A score outside 0 to 100 is rejected
first, and only a valid score is rounded to the nearest 0.5 (R5).

4. Results and comparison with the baseline

- Phase 0 GPA check: [number] students had a stored GPA differing by more than 0.5 from the R7 value.
- pr_recalculate_all_gpas with the default: changed = [x], unchanged = [y].
- pr_recalculate_all_gpas with p_min_graded => 3: changed = [x], unchanged = [y].
- [Explain in your own words why the numbers differ, and how they compare with the Phase 0 check.]
- Registration Day test: [say how many of T1 to T15 matched the expected results, and explain any difference].

 5. What I learned

Writing this module taught me how procedures and functions fit together.
The biggest lesson was parameter modes. Most parameters are IN, but
pr_round_score uses IN OUT, because the same variable goes in with 87.3 and
comes back with 87.5, and procedures like pr_enroll_student use an OUT
parameter to hand a message back to the caller. I also practised positional
and named notation: calling pr_recalculate_all_gpas with
`p_min_graded => 3` made it clear which value was which, and it let me skip
the parameters that have a default.

I learned why a function that is called from SQL must not change data, and why
returning VARCHAR2 is more practical than BOOLEAN when the result has to appear
in a SELECT or in a log message. Reusing my own objects also saved work: when I
needed the seats left in a course, I called fn_seats_left instead of writing
the query again, so a fix in one place applies everywhere.

Finally, cursors became clearer. In pr_course_report the inner cursor takes the
course ID as a parameter, so it is reopened for every course of the outer
cursor, and I could count the grades with a CASE inside the loop. I also saw
that because the module never commits, the caller can test everything and then
use ROLLBACK, which is what makes the Registration Day test repeatable


6. Challenges I faced:
Matching my real tables.** At first I assumed COURSES had department and
instructor IDs. When I ran DESC, I saw that both are plain text columns, so I
changed pr_course_report to filter on the department name directly instead of
joining DEPARTMENTS and EMPLOYEES.

The rules and their order. fn_can_enroll has to check the rules in a fixed
order, and R4 only applies to 500-level courses, so I read the first digit
of the course code to decide. I also had to be careful that the seats count
uses only Active enrollments, while ALREADY ENROLLED looks at any existing
enrollment.

Keeping the module free of COMMIT. I had to remember that no function or
procedure may commit, so the testing scripts (04 and 05) do their own ROLLBACK
at the end, and the data stays the same each time I run them.
