# Assignment 6: Guarding the Registrar Data - Triggers

Student: Dushimimana Rukundo Bless
ID: 20251SEN476
Branch: 20251sen476_dushimimana_rukundo_bless_assignment6

## Baseline Query Results (Phase 0)

Before creating the triggers, I ran the three baseline queries in `01_setup_and_baseline.sql`:

* Grade mismatches query: [X] rows returned
* Capacity check query (Active enrollments > max_students): [0 or X] rows returned
* Formatting check query (email not lowercase or name not proper case): [X] rows returned

## How the Triggers Work Together

`trg_support_pkg` holds the error code constants (`-20101` to `-20109`), the `raise_error` procedure, and the maintenance mode flag. The triggers call `trg_support_pkg.raise_error` when a rule is broken, and reuse functions from `reg_util_pkg` (like `round_score` and `letter_grade`) so score rounding and letter grades match the rest of the module.

* `trg_students_validate` cleans student names and emails on insert/update and checks email format and status.
* `trg_enrollments_before_insert` sets default enrollment date and status, checks that the student is Active, and checks the 3.0 GPA rule for 500-level courses.
* `trg_enrollments_score` blocks changing grade alone without score, checks score range `0` to `100`, rounds scores, and sets the letter grade.
* `trg_courses_protect` stops deleting a course that has enrollments and stops setting `max_students` below current Active enrollments.
* `trg_enrollments_maintenance` blocks `INSERT`, `UPDATE`, and `DELETE` on `ENROLLMENTS` when maintenance mode is on.
* `trg_students_status_cascade` sets a student's Active enrollments to `Dropped` when the student's status changes from `Active` to another status.
* `trg_enrollments_capacity` checks after an insert or status update whether any course has more Active enrollments than `max_students`.
* `trg_enrollments_audit` writes `I`, `U`, or `D` rows with old and new values into `ENROLLMENT_AUDIT`.

## Firing Order for an INSERT on ENROLLMENTS

When a row is inserted into `ENROLLMENTS` (and maintenance mode is off):

1. `trg_enrollments_maintenance` (BEFORE statement)
2. `trg_enrollments_before_insert` (BEFORE row)
3. `trg_enrollments_score` (BEFORE row, when score or grade is involved)
4. `trg_enrollments_audit` (AFTER row)
5. `trg_enrollments_capacity` (AFTER statement)

## Design Decisions

* Kept error codes and maintenance mode inside `trg_support_pkg` so error messages stay consistent and maintenance mode cannot be changed directly outside `set_maintenance_mode`.
* Put the capacity check in an `AFTER` statement trigger instead of a `BEFORE` row trigger so it can safely query `ENROLLMENTS` after rows are inserted or updated.
* Reused `reg_util_pkg` functions instead of repeating score rounding and letter grade logic inside triggers.

## Challenges Faced and Lessons Learned

* Avoiding mutating table errors (`ORA-04091`) by not querying `ENROLLMENTS` inside row-level triggers on `ENROLLMENTS`.
* Handling `NULL` values properly when checking scores, grades, and old/new audit fields.
* Writing the Go-Live test script to look up IDs dynamically and catch expected `-201xx` errors in inner blocks before rolling back.

## Answers to README Questions

### Phase 3, Question 1: Capacity Check in Row Trigger vs. Statement Trigger
When I put the capacity check inside `trg_enrollments_before_insert` and ran an `INSERT ... SELECT` statement, Oracle raised `ORA-04091` (mutating table error). This happens because a row-level trigger on `ENROLLMENTS` cannot query `ENROLLMENTS` while that table is being modified by the statement. Moving the capacity check to `trg_enrollments_capacity` (an `AFTER` statement trigger) solves this because the statement finishes first, and then the trigger checks `GROUP BY` and `HAVING` across the table safely.

### Phase 5, Question 2: `ALTER TRIGGER` Is DDL
`ALTER TRIGGER` is a DDL statement, so Oracle does an implicit `COMMIT` before and after running it. Any uncommitted `INSERT`, `UPDATE`, or `DELETE` changes in the session get committed and cannot be undone with `ROLLBACK`. That is why trigger management is kept in `07_trigger_management.sql` instead of inside the rollback-based Go-Live test script (`06_go_live_test.sql`).

### Phase 5, Question 3: Redundant Checks in `registrar_pkg`
The checks in `registrar_pkg` for active student status, course capacity, and 500-level GPA overlap with the database triggers now. I would keep them in `registrar_pkg` because the package procedures return clear `OUT` messages and log package-level messages, while the triggers protect the tables when someone makes direct SQL changes outside the package.
```[cite: 9, 10, 11, 12, 13, 14, 15, 16, 17]