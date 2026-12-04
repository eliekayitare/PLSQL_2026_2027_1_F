# Assignment 6: Guarding the Registrar Data with Triggers

Student: Nyange Arnold | ID: 23094  
Branch: `23094_nyange_arnold_assignment6`

This assignment adds a trigger layer to the registrar schema. Assignment 4
protected the data only when somebody used my procedures, and Assignment 5
moved that code into packages. The problem was that staff could still open
SQL Developer and change `STUDENTS`, `COURSES` or `ENROLLMENTS` directly. The
triggers now enforce the rules for every INSERT, UPDATE and DELETE, including
statements that never call `registrar_pkg`.

I reused `reg_constants_pkg` and `reg_util_pkg` from Assignment 5, added
`trg_support_pkg` for the error codes and maintenance mode, and recreated
`report_pkg` with the new `audit_report` procedure.

## Files and run order

Run the files in this order on the lab database:

| File | What it does |
| --- | --- |
| `01_setup_and_baseline.sql` | Creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` if they are missing, then runs the three Phase 0 baseline queries. |
| `02_trg_support_pkg.sql` | Creates `trg_support_pkg` with the nine error constants, `raise_error`, `set_maintenance_mode` and `is_maintenance_mode`, then tests the package. |
| `03_validation_triggers.sql` | Creates the four BEFORE row triggers for R1, R2, R3, R5, R6, R9 and R11. |
| `04_audit_cascade_triggers.sql` | Creates the audit, cascade, capacity and maintenance triggers for R4, R7, R8 and R10. |
| `05_report_pkg_audit.sql` | Recreates `report_pkg` with the new `audit_report` procedure. |
| `06_go_live_test.sql` | Runs G1 to G18 with plain SQL, calls `audit_report`, then rolls everything back and proves the reset. |
| `07_trigger_management.sql` | Lists the triggers, disables and enables the audit trigger, checks the final status, and runs the three baseline queries again. |
| `23094_nyange_arnold_assignment6.pdf` | Combined report with the full code listings and captured output screenshots for every test. |

`01` is safe to rerun. `06` deliberately ends with `ROLLBACK`. `07` uses
`ALTER TRIGGER`, which is DDL, so it should only be run after the Go-Live
transaction has finished.

## Phase 0 baseline

Before any trigger existed, the three queries returned:

| Query | Rows returned |
| --- | ---: |
| Grade mismatches | 13 |
| Capacity violations | 0 |
| Name/email format violations | 0 |

The grade mismatches were real. For example, enrollment 2 had score 88 but
stored grade A, and enrollment 16 had score 78.5 but stored grade B. Those
are the rows that G1 corrects through the new score trigger.

After G1 the same grade-mismatch query returned 0 rows. Because the whole
Go-Live scenario is rolled back, the 13 original rows come back in `07`;
that is expected and is evidence that the rollback restored the original
data, not evidence that the trigger failed.

## How the triggers work together

The triggers are split by job:

- `trg_students_validate` cleans and checks student data.
- `trg_enrollments_before_insert` fills the enrollment defaults and checks
  the student status and the 500-level GPA rule.
- `trg_enrollments_score` owns the score and grade rules.
- `trg_courses_protect` protects course deletion and course capacity.
- `trg_enrollments_audit` writes the audit trail.
- `trg_students_status_cascade` drops a student's active enrollments when the
  student stops being Active.
- `trg_enrollments_capacity` checks the whole course after a statement.
- `trg_enrollments_maintenance` blocks all enrollment DML in maintenance mode.

The package keeps the error messages in one format, so a trigger never types
an error number directly. Every validation error goes through
`trg_support_pkg.raise_error`.

## Firing order for an INSERT on ENROLLMENTS

For one successful row insert, the order is:

1. `trg_enrollments_maintenance` (BEFORE STATEMENT). It raises `-20108` if
   maintenance mode is on, before any row is touched.
2. `trg_enrollments_before_insert` (BEFORE ROW). It sets the date and status
   defaults, checks that the student is Active, and checks the 500-level GPA
   rule.
3. `trg_enrollments_score` (BEFORE ROW). It validates, rounds and stores the
   score, then derives the grade. Oracle does not guarantee the order between
   two BEFORE ROW triggers with the same timing, so I did not make one depend
   on the other. They change different fields and both only use `:NEW`.
4. `trg_enrollments_audit` (AFTER ROW). It writes the final `:NEW` values to
   `ENROLLMENT_AUDIT`.
5. `trg_enrollments_capacity` (AFTER STATEMENT). It checks the whole table
   for a course above `max_students`. If one is found, it raises `-20103`
   and Oracle undoes the whole statement.

If the capacity trigger rejects the statement, the AFTER ROW audit row from
step 4 is undone as part of that statement. That is why G10 does not add an
audit row even though the row triggers had already accepted the row.

For an UPDATE of `STUDENTS.status` there is another path: the BEFORE row
validation runs first, then the AFTER row cascade sets the student's Active
enrollments to `Dropped`. Those enrollment updates fire the enrollment audit,
capacity and maintenance triggers in the normal way.

## Design decisions

- The audit table uses the same data types as `ENROLLMENTS`, with a sequence
  for `audit_id`, `USER` for `changed_by` and `SYSTIMESTAMP` for `changed_at`.
- The capacity check is statement-level because it has to look at other rows
  of `ENROLLMENTS`. A row-level trigger that queries its own table causes the
  mutating-table error shown below.
- The maintenance trigger is statement-level because maintenance mode is a
  rule for the whole statement, not for each row. One check is enough, and it
  blocks the statement before any row trigger runs.
- The audit trigger is AFTER ROW so it records the values that the BEFORE
  triggers actually stored, not the values supplied by the user.
- The cascade trigger is AFTER ROW with a `WHEN` clause, so the body only runs
  when the old status is `Active` and the new status is something else.
- No trigger changes the table it is defined on. The cascade changes
  `ENROLLMENTS` from a trigger on `STUDENTS`, which is allowed.
- `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` are reused
  instead of copying the score rules into the trigger.
- There is no `COMMIT` or `ROLLBACK` in any trigger or called procedure. The
  caller owns the transaction, which is what makes the G18 rollback work.

## README question 1: the mutating-table problem

First I tried to put the capacity rule inside `trg_enrollments_before_insert`
with a query like this:

```sql
select count(*)
  into v_active
  from enrollments
 where course_id = :new.course_id
   and status = 'Active';
```

That is legal for a single row but it is the wrong level for the rule. To test
it I created a temporary row-level trigger that did this count and then ran:

```sql
insert into enrollments (enrollment_id, student_id, course_id)
select enrollment_seq.nextval, student_id, 103
from students
where student_id in (1010, 1030);
```

Oracle returned:

```text
ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
ORA-06512: at "LECTURER.TRG_DEMO_CAPACITY_ROW", line 5
ORA-04088: error during execution of trigger 'LECTURER.TRG_DEMO_CAPACITY_ROW'
```

A row-level trigger on `ENROLLMENTS` cannot query `ENROLLMENTS` while the
statement is changing it, because the table is in a changing state. The
statement-level `trg_enrollments_capacity` runs after the whole INSERT or
UPDATE has finished, so it can run one GROUP BY / HAVING query, see the final
counts, and raise `-20103` if any course is over capacity. Raising the error
also undoes the whole statement, which is the behavior G10 checks.

I dropped the temporary demonstration trigger after capturing the error, so
it is not part of the submitted trigger set.

## README question 2: ALTER TRIGGER is DDL

`ALTER TRIGGER ... DISABLE` and `ENABLE` are DDL statements. In Oracle, DDL
performs an implicit commit before and after the statement. That means any
uncommitted INSERT, UPDATE or DELETE in the session is committed before the
trigger is disabled or enabled.

This is why trigger management is not part of `06_go_live_test.sql`. The
Go-Live test depends on one transaction that can be rolled back as a whole.
If `ALTER TRIGGER` were inside that script, the implicit commit would break
the rollback proof and could leave test rows in the lab database.

In `07_trigger_management.sql` I run the management work after the Go-Live
rollback. Part B disables the audit trigger, runs the test UPDATE on
enrollment 1, shows that `ENROLLMENT_AUDIT` still has 0 rows, rolls that
UPDATE back, and then enables the trigger again.

## README question 3: which A5 registrar_pkg checks are now redundant?

The database triggers now enforce R3 (student must be Active), R4 (course
capacity) and R11 (500-level GPA). `registrar_pkg.can_enroll` still checks
those same three rules, and `registrar_pkg.record_score` still checks the
score range, rounds the score and derives the grade. Those checks are
redundant when the triggers are enabled.

I would keep them anyway. `registrar_pkg` is still the public package that
other code calls, and the extra checks keep its own error messages and
behavior stable. They also still protect the data if an administrator has
to disable a trigger for maintenance. The duplicate checks do mean a little
extra work, but the safety is worth it for a registrar system. The duplicate
enrollment check in `can_enroll` is not replaced by a trigger at all; the
unique constraint on `(student_id, course_id)` is the final guard, but the
package check gives the user a friendlier message.

## Test results

I ran all seven scripts on XEPDB1. The actual G1-G18 results were:

| Test | Expected | Actual |
| --- | --- | --- |
| G1 | 71 rows updated; 0 grade mismatches | 71 rows updated; mismatch count 0 |
| G2 | Jane / Doe / jane.doe@email.com / Active | Same, with today's date |
| G3 | `-20101` | `-20101` invalid student |
| G4 | `-20101` | `-20101` invalid status |
| G5 | Today's date and Active | Today's date and Active |
| G6 | `-20109` | `-20109` GPA too low |
| G7 | 1 enrollment set to Dropped | 1 enrollment set to Dropped |
| G8 | `-20102` | `-20102` student not active |
| G9 | Allowed | ENG101 max_students became 3 |
| G10 | `-20103`; insert undone | `-20103`; no row and no audit row left |
| G11 | `-20107` | `-20107` capacity too low |
| G12 | Score 87.5 and grade B | Score 87.5 and grade B |
| G13 | `-20104` | `-20104` invalid score |
| G14 | `-20105` | `-20105` grade-only change |
| G15 | `-20106` | `-20106` course in use |
| G16 | `-20108` | `-20108` maintenance mode |
| G17 | I = 1, U = 73, D = 0 | I = 1, U = 73, D = 0 |
| G18 | 75 enrollments, 50 students, course 115 = 35, no audit rows | Same after rollback |

The audit report printed 72 enrollments with audit rows: 71 updates from
G1, one insert from G5, one update from the G7 cascade, and one update from
G12. The report's final counts were inserts 1, updates 73, deletes 0.

After the final rollback I also checked:

- student 1049 was Active again;
- course 115 had `max_students = 35` again;
- the G2 student and the G5 enrollment were gone;
- `ENROLLMENT_AUDIT` had 0 rows;
- the eight triggers were ENABLED and `TRG_SUPPORT_PKG` and `REPORT_PKG`
  were VALID.

`07_trigger_management.sql` disabled the audit trigger, updated enrollment 1
with `score = score`, and showed that the audit count stayed at 0. It then
rolled back, enabled the trigger and showed all eight triggers ENABLED again.

## Lessons and challenges

- The mutating-table error was the biggest lesson. A row-level trigger cannot
  safely ask "how many rows are in my own table now?" The statement-level
  trigger is not just a style choice; it is required for the capacity rule.
- I had to be careful with the order of `BEFORE STATEMENT`, `BEFORE ROW`,
  `AFTER ROW` and `AFTER STATEMENT`. The audit row must be written after the
  row trigger has fixed the grade, and the capacity check must run after the
  whole statement.
- The audit trigger fires for the cascade update too. That was useful: G7
  showed both the status change to Dropped and the audit row for it.
- I learned that `RAISE_APPLICATION_ERROR` must receive a negative code. The
  constants are `PLS_INTEGER` and all nine are negative.
- SQL*Plus treated a `PROMPT` line ending in a hyphen as a continuation of
  the next line. That made the first version of `06` swallow lines such as
  `declare` and `update`. Changing the prompt lines to end with `=` fixed it.
  The same kind of thing is why I now run scripts from files instead of
  pasting long blocks into PowerShell.
- I checked `USER_ERRORS` after every package compile. The first compile of
  `report_pkg` failed until the new procedure was added to both the spec and
  the body.
- The Go-Live test leaves the original 13 grade mismatches in place after
  the rollback. I kept that deliberately because G18 is a rollback proof, not
  a data-cleaning migration. If the registrar wants the old rows corrected
  permanently, the safe production step is to run the G1 UPDATE and commit
  it as a separate, planned data fix.

## Files not included

The temporary row-level trigger used for the README question 1 demonstration
is not part of the submission. It was created only to capture the ORA-04091
error and was dropped immediately afterwards. The submitted trigger set is
exactly the eight triggers listed above.
