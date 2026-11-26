# Project guarding the Registrar Data-Triggers  – INSY 8311 Assignment 6

Name:Musabwa Kagisha Jemuel  
Student ID:20251SEN172 

## phase 0 - setup and sql baseline

`01_setup_and_baseline.sql` creates `enrollment_audit` (the data types of the copied columns are read from `user_tab_columns`, so they are the same as in `enrollments`) and `enrollment_audit_seq`, only when they are missing. It then runs the three baseline queries before any trigger exists.

rows returned by the baseline queries (copy the "rows selected" line of your own run):

| query | rows returned |
|---|---|
| grade mismatches | [fill in] |
| capacity check (an empty result is a valid answer: no course is over capacity) | [fill in] |
| formatting check | [fill in] |

`07_trigger_management.sql` runs the same three queries again at the end of the project.

## how to run

run the scripts in order as the `lecturer` user in `xepdb1`. the assignment 6 packages (`reg_constants_pkg`, `reg_util_pkg`, `report_pkg`) must already be installed.

```sql
@01_setup_and_baseline.sql
@02_trg_support_pkg.sql
@03_validation_triggers.sql
@04_audit_cascade_triggers.sql
@05_report_pkg_audit.sql
@06_go_live_test.sql
@07_trigger_management.sql
```

## schema assumptions

the assignment does not list the columns, so the code assumes these names. if one differs in your schema, change it in the scripts.

| table | columns used |
|---|---|
| students | student_id, first_name, last_name, email, status, gpa |
| courses | course_id, course_code, course_name, credits, max_students, department, semester |
| enrollments | enrollment_id, student_id, course_id, enrollment_date, score, grade, status |

the go-live test inserts a student with only `student_id`, `first_name`, `last_name` and `email`, so the other columns of `students` must accept null. new ids are `max(id) + 1`. an empty e-mail is not rejected by rule r1, so that students without an e-mail can still be updated.

## how the triggers work together

| trigger | table | timing / level | events | rules |
|---|---|---|---|---|
| trg_students_validate | students | before / row | insert or update | r1 |
| trg_students_status_cascade | students | after / row, with when | update of status | r8 |
| trg_enrollments_maintenance | enrollments | before / statement | insert or update or delete | r10 |
| trg_enrollments_before_insert | enrollments | before / row | insert | r2, r3, r11 |
| trg_enrollments_score | enrollments | before / row | insert or update of score, grade | r5, r6 |
| trg_enrollments_audit | enrollments | after / row | insert or update or delete | r7 |
| trg_enrollments_capacity | enrollments | after / statement | insert or update of status | r4 |
| trg_courses_protect | courses | before / row | delete or update of max_students | r9 |

all of them raise their errors through `trg_support_pkg.raise_error` with a constant from `trg_support_pkg`, and use `reg_util_pkg` (`letter_grade`, `round_score`) and `reg_constants_pkg` for every value. none of them commits or rolls back.

the triggers also fire each other. when a student stops being active, `trg_students_status_cascade` updates `enrollments`, and that update fires the maintenance, audit and capacity triggers of `enrollments`.

### order of firing for an insert on enrollments

1. `trg_enrollments_maintenance` - before statement: once, before any row is touched; stops the statement in maintenance mode (r10)
2. `trg_enrollments_before_insert` - before row, for each row: default date and status, student active, gpa for 500-level courses (r2, r3, r11)
3. `trg_enrollments_score` - before row, for each row: score range, rounding, grade (r5, r6). it is declared with `follows trg_enrollments_before_insert`, so its place is fixed and not left to chance
4. the row is inserted
5. `trg_enrollments_audit` - after row, for each row: writes the audit row (r7)
6. `trg_enrollments_capacity` - after statement: once, after all rows: checks every course against max_students (r4)

## design decisions

- the error codes, the texts and the maintenance flag are in `trg_support_pkg`, so the triggers stay short and every message has the same format.
- the maintenance flag is a private variable in the package body and can only be changed through `set_maintenance_mode`. it belongs to the session, so it only affects the session that switched it on.
- rule r4 is in a statement-level trigger, because a row-level trigger cannot read `enrollments` (question 1).
- rule r10 is also statement level: it is checked once per statement, before any row is touched, and also blocks a statement that would change no row.
- `trg_enrollments_score` derives the grade from the score on every insert and update, so a wrong grade cannot be stored.
- the audit trigger is after / row, so it records only changes that passed all the checks.
- the `when` clause of `trg_students_status_cascade` cannot use package constants, so it contains the literal 'Active'. its body uses the constants.
- no trigger checks that a student or a course exists: the foreign keys do that.
- the audit table has no foreign keys, so the audit rows of a deleted enrollment can stay.

## lessons learned

- a trigger enforces the rules for every way of changing the data, even plain sql in sql developer, which the packages cannot do.
- a row-level trigger must not read its own table; rules that look at other rows belong in a statement-level trigger.
- when several triggers fire for the same event, `follows` makes the order explicit.
- one `raise_error` procedure and one set of constants make all messages and the tests consistent (the tests compare `sqlcode` with the constants).
- triggers fire each other (the cascade fires the audit trigger), so every change has to be thought through together.

## challenges faced

- keeping the row-level triggers free of queries on their own table.
- the capacity rule: it had to move to a statement-level trigger.
- the `when` clause cannot use package constants.
- the test must leave no trace: everything runs in one transaction that ends with `rollback`, so trigger management (ddl) had to stay in another script.
- the column names of the schema had to be assumed (see above).

## answers to the readme questions

**question 1 (phase 3): capacity check inside `trg_enrollments_before_insert`, tested with an `insert ... select`.**

the temporary trigger `trg_capacity_row_try` in `04_audit_cascade_triggers.sql` runs the capacity query on `enrollments` inside a row-level trigger. the `insert ... select` then fails with `ora-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it` (the screenshot of this error is in the report). it means that while the statement is still inserting rows the table is in a changing state, and a row-level trigger on that table is not allowed to read it, because the result would depend on how many rows were already inserted. the statement-level trigger `trg_enrollments_capacity` solves this: it runs once, after the statement has finished. at that moment the table is stable, so the count of active enrollments per course is complete and the trigger can compare it with `max_students`. if a course is over capacity it raises -20103 and the whole statement is undone.

**question 2 (phase 5): `alter trigger` is a ddl statement. what does that mean for uncommitted changes, and why is trigger management outside the go-live test?**

every ddl statement commits the current transaction implicitly, before and after it runs. an `alter trigger` in the middle of a session would therefore commit all the uncommitted changes made so far, and they could not be rolled back any more. the go-live test depends on one transaction that is rolled back at the end, to prove that the data returns to its original state. an `alter trigger` inside it would make the earlier test changes permanent. that is why `07_trigger_management.sql` is a separate script that runs after the test, when nothing is pending.

**question 3 (phase 5): which checks of the assignment 5 `registrar_pkg` became redundant, and would I remove them?**

the checks of `can_enroll` for an inactive student (r3), a full course (r4) and a low gpa for a 500-level course (r11) are now done by the triggers as well. i would keep them. the triggers are the safety net that works for every way of changing the data, but they can only raise an error. the package checks run first and give the caller a clear message ('Rejected: COURSE FULL'), write the rejected attempt to `registrar_log` and update the session counters, and none of this would happen if the package only waited for the trigger error. the cost of the duplicate is small, because both use the same constants from `reg_constants_pkg`. the only risk is that the two places could disagree after a change, so a change of a rule must be made in both.
