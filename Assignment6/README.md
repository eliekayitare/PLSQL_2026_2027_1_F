INSY 8311 - Assignment 6: Guarding the Registrar Data (Triggers)

Student: Guy Nkubana  
Student ID: 29056  
Branch: `29056_guy_nkubana_assignment6`

## 1) What This Is

The rules of the Registrar Module moved into the database itself. Eight
triggers and one support package, `trg_support_pkg`, enforce the rules R1 to R11
on `STUDENTS`, `ENROLLMENTS` and `COURSES` whatever way the data is changed:
through `registrar_pkg`, or with plain INSERT, UPDATE and DELETE statements in
SQL Developer. Every change to `ENROLLMENTS` is also written to a new table,
`ENROLLMENT_AUDIT`, and `report_pkg.audit_report` prints the audit trail.

## 2) Prerequisites

- Oracle Database (XEPDB1) with the class schema, connected as the `lecturer`
  user in SQL Developer or SQL*Plus.
- The packages from Assignment 5 (`reg_constants_pkg`, `reg_util_pkg`,
  `registrar_pkg`, `report_pkg`) must exist and be VALID, because the triggers
  and `trg_support_pkg` use them.
- The sequence `enrollment_seq` (used by the Go-Live test).

## 3) How to Run

1. Clone the class repository and check out this branch:

   ```
   git clone <class-repo-url>
   cd <class-repo>
   git checkout 29056_guy_nkubana_assignment6
   ```

2. Navigate to the project folder:

   ```
   cd Assignment6
   ```

3. Connect as the `lecturer` user to `XEPDB1`:

   ```
   sqlplus lecturer/<password>@localhost:1521/XEPDB1
   ```

   or open the connection in SQL Developer.

4. Run the scripts in the order of their numbers. Script 01 must run before any
   trigger exists, because it records the clean baseline:

   ```
   @01_setup_and_baseline.sql
   @02_trg_support_pkg.sql
   @03_validation_triggers.sql
   @04_audit_cascade_triggers.sql
   @05_report_pkg_audit.sql
   @06_go_live_test.sql
   @07_trigger_management.sql
   ```

5. Check each script for errors before running the next one. Compile problems
   can be listed with:

   ```
   select name, type, line, text from user_errors order by name, sequence;
   ```

6. Script 06 ends with `ROLLBACK`, so it can be run again and again. Script 01
   can be rerun (it checks first whether the table and sequence exist). Scripts
   02 to 05 use `CREATE OR REPLACE`. Script 07 runs `ALTER TRIGGER` (DDL), so run
   it after 06 and never in the middle of a transaction you want to undo.

## 4) How the Triggers Work Together

| Trigger | Table | Timing / level | Events | Rules |
|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row (WHEN) | UPDATE OF status | R8 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

Every error is raised through `trg_support_pkg.raise_error` with a constant
from the package, so all messages have the same format and no error number is
typed inside a trigger.

Order in which the triggers fire for an INSERT on ENROLLMENTS:

1. `trg_enrollments_maintenance` (BEFORE, statement level), once for the whole
   statement. It stops everything if maintenance mode is on.
2. `trg_enrollments_before_insert` (BEFORE, row level): default date and
   status, then the checks for an Active student and for the GPA of a 500-level
   course.
3. `trg_enrollments_score` (BEFORE, row level, declared with `FOLLOWS
   trg_enrollments_before_insert` so the order is fixed): checks and rounds the
   score and sets the grade.
4. The row is inserted.
5. `trg_enrollments_audit` (AFTER, row level): writes the audit row.
6. `trg_enrollments_capacity` (AFTER, statement level), once after all rows are
   inserted: checks that no course is over capacity, and undoes the whole
   statement if one is.

The Go-Live test shows this order in the output: the audit row of the insert in
G5 already shows status `null -> Active`, so the defaults of step 2 were
applied before the audit trigger ran, and in G10 the insert is undone by the
capacity trigger at step 6, after the row and its audit row were written.

The cascade trigger is a chain: when a student stops being Active, the update of
his or her enrollments fires the enrollment triggers too (maintenance, audit and
capacity), so every dropped enrollment is audited (see enrollment 59 in the
audit report).

## 5) Design Decisions

- Validation triggers are BEFORE row triggers, so the values can be fixed by
  assigning to `:new` before they are stored. The e-mail and status of a
  student are only checked when they are inserted or changed, so an unrelated
  update (such as a GPA recalculation) never fails because of old data. A
  missing e-mail is left empty, not rejected.
- The grade is always derived from the score in `trg_enrollments_score`: a
  statement that changes the grade without the score is rejected (R6), and an
  update that touches the score recalculates the grade, which is why G1 fixes
  all wrong grades.
- A row-level trigger never reads the table it is defined on. The capacity rule
  (R4) needs to look at all the rows of `ENROLLMENTS`, so it is a statement-level
  trigger.
- `trg_students_status_cascade` uses a WHEN clause with the literal `'Active'`,
  because a WHEN clause cannot use package constants.
- The audit trigger logs every row that is touched, even when an update leaves
  the values unchanged. This is why G1 creates one audit row per graded
  enrollment.
- The maintenance flag is a private variable in `trg_support_pkg`, so it can
  only be changed through `set_maintenance_mode`. It belongs to the session, so
  it never stays on for other users.
- No trigger or procedure called by a trigger contains COMMIT or ROLLBACK.

## 6) Testing Process

I ran the seven scripts in order and checked each one for errors before moving
on. Before any trigger existed I ran the three baseline queries. Then I tested
`trg_support_pkg` with a short block (two error codes, the maintenance flag and
the Assignment 5 helpers). The Go-Live test (script 06) attacks the tables with
plain SQL, each test in its own block, comparing `SQLCODE` with the constant of
the matching error. It ends with `ROLLBACK`, and I checked with SQL that the
counts were back to what they were before.

Baseline counts (script 01, before any trigger):

- Grade mismatches: 13 rows (the same 13 enrollments whose grade was corrected
  in G1, as the audit report shows).
- Capacity check: 0 rows (an empty result: no course had more Active enrollments
  than seats).
- Formatting check: 0 rows (all e-mails were already in lower case and all names
  in proper case, so the existing data was clean and the triggers protect the
  data from now on).

Trigger management (script 07): with `trg_enrollments_audit` disabled, the
update of enrollment 1 wrote 0 audit rows, which shows what the trigger does.
After the rollback and enabling the trigger again, every trigger and package was
VALID and the triggers were ENABLED, and the three baseline queries returned the
same rows as in Phase 0, because the Go-Live test is rolled back.

Go-Live results (full table with screenshots is in the report):

- G1 to G16 and G18 all printed PASS.
- G1: 66 rows updated and 0 grade mismatches afterwards. G17: I = 1, U = 68,
  D = 0. G18: 70 enrollments, 50 students, course 115 back to 35 seats, 0 audit
  rows.
- The numbers in G1, G17 and G18 differ from the assignment because my
  `enrollments` table has 70 rows and not 75 (see Challenges).

## 7) README Questions

Question 1 (Phase 3): capacity check inside `trg_enrollments_before_insert`,
tested with an INSERT ... SELECT.

I tried to put the capacity check (a query counting the Active enrollments of
the course on `enrollments`) inside a row-level BEFORE INSERT trigger and tested
it with an `INSERT ... SELECT` that inserts several rows. The statement failed
with `ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may
not see it`. It means that a row-level trigger is not allowed to read or change
the table that the statement is changing at that moment: while the statement is
still inserting rows, the table is half-changed, so what the trigger would read
depends on how many rows were already inserted, and Oracle refuses to give that
unreliable answer. A statement-level trigger solves it because it runs once,
after the whole INSERT or UPDATE has finished. The table is complete and stable
at that point, so `trg_enrollments_capacity` can run one `GROUP BY ... HAVING`
query over it and, if a course is over capacity, raise the error, which undoes
the whole statement (G10 shows the insert undone, with 0 rows left).

Question 2 (Phase 5): what does `ALTER TRIGGER` being DDL mean for uncommitted
changes, and why is trigger management kept out of the Go-Live test?

A DDL statement ends the current transaction: Oracle commits before it runs and
again after it. So if I had run `ALTER TRIGGER ... DISABLE` in the middle of the
Go-Live test, everything the test had changed so far would have been committed
and the final `ROLLBACK` could no longer undo it, so the data would not be back
to its original state and the test could not be repeated. That is why the
Go-Live test only uses plain INSERT, UPDATE and DELETE and ends with ROLLBACK,
and why the trigger management is in a separate script (07) that is run when
nothing is pending. In script 07 the order is also chosen with this in mind:
the trigger is disabled first (nothing pending), then the update is made, then
`ROLLBACK`, then the trigger is enabled again.

Question 3 (Phase 5): which checks inside `registrar_pkg` have become
redundant now that the triggers enforce R3, R4 and R11?

The checks for an Active student (R3), for the course capacity (R4) and for the
GPA of 500-level courses (R11) inside the private `can_enroll`, and the score
range check and the rounding and grade lookup in `record_score` (R5, R6), are
now enforced a second time by the triggers, so they are redundant as rules. I
would keep them, for two reasons. First, they let the package give a friendly
answer: `registrar_pkg.enroll_student` returns `Rejected: COURSE FULL` and logs
`ENROLL_REJECTED`, while without the checks the trigger would raise an
ORA-20103 exception that the package does not handle, so the caller would get an
error instead of a message and no rejection would be logged. Second, they save
a failed INSERT: the package finds the problem before it tries to write.
The triggers stay as the safety net for people who bypass the package, which is
the point of this assignment.

## 8) Lessons Learned

- Triggers enforce the rules for everyone: the Go-Live test bypasses
  `registrar_pkg` with plain SQL, and every test from G1 to G16 and G18 passed.
- A row-level trigger cannot look at its own table (ORA-04091), so rules about
  several rows, like the capacity, belong in a statement-level trigger.
- A BEFORE trigger can fix the data (names, e-mail, score, grade, defaults),
  while an AFTER trigger is the right place for the audit trail, because the row
  has really been written.
- The predicates `INSERTING`, `UPDATING('column')` and `DELETING` let one
  trigger handle several events, and the WHEN clause keeps a trigger from
  running when it is not needed.
- Errors raised with `RAISE_APPLICATION_ERROR` undo the whole statement, which
  is why a failed insert leaves nothing behind (G10).
- Changing a status can start a chain of triggers (the cascade in G7), so the
  audit trail has to be checked too.
- When a number differs from the expected one, check the data first: all the
  differences in this project come from my data, not from the triggers.

## 9) Challenges

- My `enrollments` table has 70 rows, not 75 (the IDs 8, 20, 26, 50 and 70 are
  missing). They were most likely deleted during practice sessions in class, but
  I cannot see deleted rows, so I cannot prove it. This is why G1 updated 66
  rows and not 71, why G17 shows U = 68 and not 73 (66 from G1, 1 from the
  cascade in G7 and 1 from G12), and why G18 shows 70 enrollments. The gap in G1
  is exactly 5, the number of missing rows, so most likely all five missing
  enrollments were graded.
- Every error message in the output is followed by extra lines (`ORA-06512` and
  `ORA-04088`). They are the call stack that Oracle adds when an error is raised
  inside a trigger. The error code in the first line is the one the tests
  compare with the constant.
- The GPA message of G6 shows `needs a GPA of 3`, because the constant 3.0 is
  printed as 3. It is only a display detail.
- Making sure the triggers do not block each other, for example that the
  cascade of G7 passes through the maintenance, audit and capacity triggers
  without a problem.
- The rules table of the assignment was hard to read: the rule numbers, the
  descriptions and the error codes were mixed together. I matched each error code
  to its rule using the task texts (for example -20109 for the GPA rule R11,
  -20108 for maintenance mode R10, -20102 for a student who is not Active) and
  kept the nine constants in `trg_support_pkg` exactly as the assignment names
  them.
- Deciding when `trg_students_validate` should check the data. If the e-mail and
  status were checked on every update, an unrelated update (like the GPA
  recalculation of `registrar_pkg`) could fail because of old data, so they are
  only checked when they are inserted or changed.
- Keeping the order of the triggers on an INSERT predictable. Two BEFORE row
  triggers fire on the same event, so `trg_enrollments_score` is declared with
  `FOLLOWS trg_enrollments_before_insert`.
- Planning the order of the DDL in script 07: `ALTER TRIGGER` commits, so the
  trigger is disabled first, the update is made and rolled back, and only then
  is the trigger enabled again.

## 10) File Structure

```
Assignment6/
├── 01_setup_and_baseline.sql          # Phase 0
├── 02_trg_support_pkg.sql             # Phase 1
├── 03_validation_triggers.sql         # Phase 2
├── 04_audit_cascade_triggers.sql      # Phase 3
├── 05_report_pkg_audit.sql            # Phase 4
├── 06_go_live_test.sql                # Phase 5
├── 07_trigger_management.sql          # Phase 5
├── README.md                          # this file
└── 29056_guy_nkubana_assignment6.pdf  # report: code, screenshots, test table
```
