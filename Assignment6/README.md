**Assignment 6:**
Guarding the Registrar Data - Triggers

Student: Ingabire Urujeni Rena ID: 20251SEN476

Branch: 20251SEN244_Rena_Ingabire_Urujeni_assignment6

## Folder Structure

Assignment6/
├── 01_setup_and_baseline.sql

├── 02_trg_support_pkg.sql

├── 03_validation_triggers.sql #

├── 04_audit_cascade_triggers.sql

├── 05_report_pkg_audit.sql

├── 06_go_live_test.sql

├── 07_trigger_management.sql

├── 20251SEN244_Rena_Ingabire_Urujeni_assignment6.pdf

└── README.md # Project overview, execution order, and conceptual answers

## Execution Order

Run the scripts sequentially in Oracle SQL Developer or SQL\*Plus:

1. `01_setup_and_baseline.sql` — Initializes the audit table/sequence and captures pre-trigger data anomalies.
2. `02_trg_support_pkg.sql` — Compiles the support package specification and body.
3. `03_validation_triggers.sql` — Creates data normalization and business rule validation triggers.
4. `04_audit_cascade_triggers.sql` — Creates DML audit, cascade drop, and seat capacity triggers.
5. `05_report_pkg_audit.sql` — Compiles the audit reporting package.
6. `06_go_live_test.sql` — Executes tests G1–G18 in a single transaction, prints the audit report, and rolls back changes.
7. `07_trigger_management.sql` — Demonstrates inspecting, disabling, and re-enabling triggers.

**Answers to README Questions**

Phase 3, Question 1: Capacity Check in Row Trigger vs. Statement Trigger
When I put the capacity check inside trg_enrollments_before_insert and ran an INSERT ... SELECT statement, Oracle raised ORA-04091 (mutating table error). This happens because a row-level trigger on ENROLLMENTS cannot query ENROLLMENTS while that table is being modified by the statement. Moving the capacity check to trg_enrollments_capacity (an AFTER statement trigger) solves this because the statement finishes first, and then the trigger checks GROUP BY and HAVING across the table safely.

Phase 5, Question 2: ALTER TRIGGER Is DDL
ALTER TRIGGER is a DDL statement, so Oracle does an implicit COMMIT before and after running it. Any uncommitted INSERT, UPDATE, or DELETE changes in the session get committed and cannot be undone with ROLLBACK. That is why trigger management is kept in 07_trigger_management.sql instead of inside the rollback-based Go-Live test script (06_go_live_test.sql).

Phase 5, Question 3: Redundant Checks in registrar_pkg
The checks in registrar_pkg for active student status, course capacity, and 500-level GPA overlap with the database triggers now. I would keep them in registrar_pkg because the package procedures return clear OUT messages and log package-level messages, while the triggers protect the tables when someone makes direct SQL changes outside the package.

**Challenges Encountered**

1.Starting Data Difference

2.Changing Sequence IDs

**Lesson learnt**

Keep `ALTER TRIGGER` Separate: Put trigger enable/disable commands in their own file (`07_trigger_management.sql`) so they don't break `ROLLBACK` tests.
