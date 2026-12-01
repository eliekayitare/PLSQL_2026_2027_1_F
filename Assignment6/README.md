# Assignment 6: Guarding the Registrar Data - Triggers

Student: Davy Karl Karuranga  
Student ID: 29197  
Course: INSY 8311 - Database Development with PL/SQL  
Branch: `29197_davy_karuranga_assignment6`

## Purpose

This project adds database-level checks to the Registrar Module built in Assignments 4 and 5. The triggers apply validation rules even when someone changes records directly with SQL. The project also adds an enrollment audit table and a support package for standard error messages and maintenance mode.

## Files and run order

Run these in Oracle SQL Developer using **F5 (Run Script)**, in order:

1. `01_setup_and_baseline.sql` - creates the audit table and sequence if missing, then runs three starting checks.
2. `02_trg_support_pkg.sql` - creates a shared package for errors and session maintenance mode.
3. `03_validation_triggers.sql` - creates the four BEFORE ROW validation triggers.
4. `04_audit_cascade_triggers.sql` - creates the audit, student status cascade, capacity, and maintenance triggers.
5. `05_report_pkg_audit.sql` - updates the Assignment 5 report package by adding `audit_report`.
6. `06_go_live_test.sql` - runs G1 to G18 using ordinary SQL inside test blocks; displays PASS/FAIL and rolls back.
7. `07_trigger_management.sql` - reviews trigger status and temporarily disables the audit trigger to demonstrate management. Run it only after file 06.

The Assignment 5 packages `reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg`, and `report_pkg` must already be installed and valid. The database must start with the assignment's original test data. In particular, test G18 expects 75 enrollments, 50 students and course 115 capacity 35.

## Design explanation

`trg_support_pkg` stores error codes and a maintenance flag for the current Oracle session. The trigger code calls its `raise_error` procedure instead of repeating error messages and numbers. The validation triggers normalize student fields, fill missing enrollment fields, and keep scores and grades consistent. An AFTER ROW trigger writes enrollment changes to `enrollment_audit`. An AFTER STATEMENT trigger checks course capacity after a complete statement, avoiding a row-trigger query against the mutating ENROLLMENTS table. The student status trigger changes Active enrollments to Dropped when a student leaves Active status. `report_pkg.audit_report` reads the audit history with cursors.

For an ENROLLMENTS INSERT, Oracle runs statement-level BEFORE logic, row-level BEFORE logic, the row insertion, row-level AFTER auditing, then the statement-level AFTER capacity check. Oracle does not guarantee the exact order between multiple BEFORE ROW triggers unless you specify ordering; these triggers are written so they do not require an order between each other.

## Evidence and results to record

After running the scripts, record actual row counts from the three Phase 0 queries and take screenshots of the outputs. Save the successful package and trigger compilation messages, the support package tests, `audit_report`, the G1-G18 output, and trigger management query results. The PDF report is intentionally not included yet because its required screenshots and actual-result table must come from Oracle.

Phase 0 row counts (enter from your query results): grade mismatches: ___ ; over-full courses: ___ ; student formatting mismatches: ___ .

## Questions to explain in your own words after testing

**Phase 3: Mutating-table issue.** A BEFORE ROW trigger on ENROLLMENTS cannot safely query ENROLLMENTS to count other rows. Oracle may raise ORA-04091 because the table is being modified. The statement-level capacity trigger runs after the row modifications and can check the complete result. Capture the required experimental error before removing the temporary incorrect trigger; do not keep it in the final project.

**Phase 5: Trigger management and transactions.** `ALTER TRIGGER` is DDL. Oracle implicitly commits outstanding work around DDL, so trigger management must be done after the rollback-based Go-Live test, not in the same test transaction.

**Phase 5: Checks also present in Assignment 5.** Student active status, course capacity and 500-level GPA conditions are checked both by the registrar package and the new triggers. Package checks provide user-friendly rejection messages; triggers are a final guard even when SQL bypasses the package. Explain which checks you would retain in your implementation.

## Notes before submission

- Do not push to `main` or create a pull request. Use the dedicated branch of the **class** repository.
- Keep the required trigger header comments. SQL keywords and identifiers are lowercase where practical.
- Run `06_go_live_test.sql` **before** `07_trigger_management.sql`. Never put COMMIT or ROLLBACK inside a trigger.
- Use your screenshots to complete the PDF test table and describe the results you actually observed.
