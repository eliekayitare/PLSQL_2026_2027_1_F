# Assignment 4 - The AUCA Registrar Module (INSY 8311)

**Student:** Umuhire Sangwa Thania | **ID:** 29314
**Branch:** `29314_Umuhire_Sangwa_Thania_assignment4`

## 1. How the module is organised

| Script | Phase | What it contains |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `REGISTRAR_LOG` table, `REGISTRAR_LOG_SEQ`, three baseline SQL queries |
| `02_functions.sql` | 1 | `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll` + SELECT proofs |
| `03_procedures.sql` | 2 | `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa` |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas` (cursor FOR loop), `pr_course_report` (outer + parameterised inner cursor) |
| `05_registration_day_test.sql` | 4 | One anonymous block simulating Registration Day, ending with `ROLLBACK` |

The scripts run in numeric order on a fresh lab database (XEPDB1, user `lecturer`).

The objects form layers, and each layer reuses the one below it instead of repeating logic:

```
pr_enroll_student  -> fn_can_enroll -> fn_seats_left
                   -> fn_student_name, pr_log_action
pr_record_score    -> pr_round_score, fn_letter_grade, pr_log_action
pr_recalculate_gpa -> fn_student_average, pr_log_action
pr_recalculate_all_gpas -> pr_recalculate_gpa
pr_course_report   -> fn_seats_left, fn_letter_grade
```

Rules R1-R9 are each enforced in exactly one place: R1-R4 in `fn_can_enroll`, R5 in
`pr_round_score` and `pr_record_score`, R6 in `fn_letter_grade`, R7 in `pr_recalculate_gpa`,
R8 in `pr_log_action`, and R9 by never issuing `COMMIT`/`ROLLBACK` inside any function or
procedure. Only the test scripts (the "calling programs") use `ROLLBACK`.

## 2. Design decisions

**Why `fn_can_enroll` returns VARCHAR2 and not BOOLEAN.**
- A function that only says TRUE/FALSE cannot tell the caller *why* an enrollment failed. The
  Registrar needs the reason ('COURSE FULL', 'GPA TOO LOW', ...) both in the message and in
  `REGISTRAR_LOG.details`, so one text value carries both the verdict ('OK') and the reason.
- BOOLEAN is a PL/SQL type, not an SQL type (before Oracle 23ai). If a BOOLEAN function were used
  in a SELECT, for example `SELECT fn_can_enroll_bool(1010, 103) FROM dual`, Oracle would raise
  `ORA-06552: PL/SQL: Statement ignored` with `PLS-00382: expression is of wrong type`, because
  SQL cannot receive or display a BOOLEAN. A VARCHAR2 function can be used directly in SELECT,
  WHERE and ORDER BY, which Phase 1 requires.

**Functions never change data.** All five helper functions only read, so they can be called
from SQL. Every INSERT/UPDATE lives in a procedure.

**Order of the checks in `fn_can_enroll`.** The checks follow the order in the assignment
(student found, active, course found, already enrolled, full, GPA), so the "first failing rule"
is always the one the specification expects. `fn_seats_left` is reused for R3.

**"Already enrolled" looks at any enrollment row** of that student in that course (any status),
because R2 says a student cannot be enrolled twice in the same course.

**Rounding to 0.5.** `ROUND(score * 2) / 2` rounds 87.3 to 87.5. Scores are only rounded after the
0-100 range check, so 105 is rejected and never stored.

**Message formatting.** `TO_CHAR(x, 'FM990.9')` followed by `RTRIM(..., '.')` prints 87.5 as
`87.5` and 91 as `91` (not `91.` or `.5`), matching 'Score saved: 91 (A)'.

**Logging a missing enrollment.** `pr_record_score` reads the old score, student and course with
aggregate functions (`MAX`), which return NULL instead of raising `NO_DATA_FOUND`. The missing
enrollment is then detected with `SQL%ROWCOUNT = 0` after the UPDATE, as required.

**Constants instead of magic numbers.** Thresholds (3.0 GPA for 500-level courses, 0 and 100 for
scores, 4.00 maximum GPA, divisor 25) are declared as constants in the object that uses them.

**Named notation.** `p_min_graded` has a default but sits before two OUT parameters, so the
default can only be used with named notation, e.g.
`pr_recalculate_all_gpas(p_changed => v1, p_unchanged => v2)`.

## 3. Test results and comparison with the Phase 0 baseline

All 15 test cases (T1-T15) are in `05_registration_day_test.sql`; the actual outputs are in the
PDF report. The script ends with `ROLLBACK`, so it can be run again and gives the same results.

Comparison of Phase 3.1 with the Phase 0 GPA check (fill in from your own output):

- `pr_recalculate_all_gpas`: Uses a cursor to recalculate GPAs for eligible active students and counts changed and unchanged records.
- `pr_course_report`: Uses explicit and parameterized cursors to report course information, enrollment statistics, average scores, and grade distributions.

The demonstrations produced these results:
- Default GPA recalculation: 50 changed, 0 unchanged.
- Minimum of three graded courses: 0 changed, 6 unchanged.
- English report: 1 course, 3 enrollments, average score 93, and 3 A grades.
- All-departments report: 15 courses and 75 enrollments.

## 4. Lessons learned

- IN, OUT and IN OUT modes: `pr_round_score` shows why IN OUT is useful (the same variable goes in
  and comes back rounded), while OUT parameters let a procedure return several values at once
  (`p_message`, `p_old_gpa`/`p_new_gpa`, `p_changed`/`p_unchanged`).
- Small, single-purpose objects are easier to test and reuse. Each business rule lives in one
  place, so a change to a rule means editing only one object.
- Letting the caller own the transaction (R9) is what made the Registration Day test repeatable:
  everything is undone with one `ROLLBACK`.
- Aggregates such as `MAX`/`AVG` return NULL on an empty set instead of raising
  `NO_DATA_FOUND`, which is handy for optional lookups.
- Default values, positional and named notation each have a place; named notation makes calls
  with several OUT parameters much more readable.

## 5. Challenges faced

- **Number formatting in messages:** a plain `TO_CHAR(0.5)` gives `.5` and a score of 91 should not
  appear as `91.0`. The `FM` format mask with `RTRIM` solved this.
- **Default parameter before OUT parameters:** I had to use named notation to skip
  `p_min_graded` when calling `pr_recalculate_all_gpas`.
- **Keeping functions free of side effects** while still reusing them inside procedures.
- **Making the test repeatable:** finding the new enrollment ID with SQL instead of typing it, and
  counting only the log rows created in this run (`log_id` greater than the starting maximum).
- **Cursor design for `pr_course_report`:** the outer cursor uses the `p_department` filter
  (NULL means all departments) and the inner cursor takes the course ID as a parameter.

## 6. Assumptions about the schema

The lab schema was set up earlier; the scripts assume these column names (check with `DESC`
and adjust if your tables differ):

- `STUDENTS(student_id, first_name, last_name, gpa, status)`
- `COURSES(course_id, course_code, course_name, max_students, department_id, instructor_id)`
- `ENROLLMENTS(enrollment_id, student_id, course_id, enrollment_date, status, grade, score)`
  with the sequence `ENROLLMENT_SEQ`
- `EMPLOYEES(employee_id, first_name, last_name)` and `DEPARTMENTS(department_id, department_name)`
