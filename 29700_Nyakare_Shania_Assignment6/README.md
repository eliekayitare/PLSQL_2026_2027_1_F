# Assignment 6: Registrar Module Triggers

Names: Nyakare Shania

Student ID: 29700

Branch: 29700_Nyakare_Shania_assignment6

Course: Database Development with PL/SQL

## Overview

This repository contains the database scripts and report for Assignment 6. It moves the rules R1 to R11 into the database as triggers, so they still work when someone changes the tables directly with plain SQL. It also adds an audit table, an audit report, a Go-Live test and a script to manage the triggers.

## Prerequisites

- Oracle SQL Developer or VS Code with the Oracle SQL Developer extension.
- The starter tables are loaded: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS.
- The Assignment 5 packages reg_constants_pkg, reg_util_pkg and report_pkg are VALID.

## How to Run

Run each script with Run Script (F5), in this order.

| Order | Script                        | Phase   |
| ----- | ----------------------------- | ------- |
| 1     | 01_setup_and_baseline.sql     | Phase 0 |
| 2     | 02_trg_support_pkg.sql        | Phase 1 |
| 3     | 03_validation_triggers.sql    | Phase 2 |
| 4     | 04_audit_cascade_triggers.sql | Phase 3 |
| 5     | 05_report_pkg_audit.sql       | Phase 4 |
| 6     | 06_go_live_test.sql           | Phase 5 |
| 7     | 07_trigger_management.sql     | Phase 5 |

Notes:

- The ORA-04091 experiment is a comment at the end of script 04. To run it, remove the comment marks, run only that block, then put them back.
- Script 07 uses ALTER TRIGGER, so run it after the Go-Live test.

## What Each Script Does

| Script                    | What it does                                                            |
| ------------------------- | ----------------------------------------------------------------------- |
| 01_setup_and_baseline     | Creates ENROLLMENT_AUDIT and its sequence. Runs three baseline queries. |
| 02_trg_support_pkg        | Error codes, error messages and maintenance mode.                       |
| 03_validation_triggers    | Four BEFORE row triggers that clean and check the data.                 |
| 04_audit_cascade_triggers | Audit, cascade, capacity and maintenance triggers.                      |
| 05_report_pkg_audit       | Adds audit_report to report_pkg.                                        |
| 06_go_live_test           | Tests G1 to G18 with plain SQL, then ROLLBACK and proof.                |
| 07_trigger_management     | Lists, disables and enables a trigger. Checks that everything is VALID. |


## Rules and Triggers

| Trigger                       | Table       | Timing and level      | Events                           | Rules       |
| ----------------------------- | ----------- | --------------------- | -------------------------------- | ----------- |
| trg_students_validate         | STUDENTS    | BEFORE, row           | INSERT or UPDATE                 | R1          |
| trg_enrollments_before_insert | ENROLLMENTS | BEFORE, row           | INSERT                           | R2, R3, R11 |
| trg_enrollments_score         | ENROLLMENTS | BEFORE, row           | INSERT or UPDATE OF score, grade | R5, R6      |
| trg_courses_protect           | COURSES     | BEFORE, row           | DELETE or UPDATE OF max_students | R9          |
| trg_enrollments_audit         | ENROLLMENTS | AFTER, row            | INSERT or UPDATE or DELETE       | R7          |
| trg_students_status_cascade   | STUDENTS    | AFTER, row, with WHEN | UPDATE OF status                 | R8          |
| trg_enrollments_capacity      | ENROLLMENTS | AFTER, statement      | INSERT or UPDATE OF status       | R4          |
| trg_enrollments_maintenance   | ENROLLMENTS | BEFORE, statement     | INSERT or UPDATE or DELETE       | R10         |


## How the Triggers Work Together

Order of the triggers when a row is inserted into ENROLLMENTS:

| Step | Trigger                       | What it does                                                      |
| ---- | ----------------------------- | ----------------------------------------------------------------- |
| 1    | trg_enrollments_maintenance   | Stops the statement in maintenance mode.                          |
| 2    | trg_enrollments_before_insert | Fills date and status. Checks student and GPA.                    |
| 3    | trg_enrollments_score         | Checks, rounds and grades the score. Runs after step 2 (FOLLOWS). |
| 4    | trg_enrollments_audit         | Writes the audit row.                                             |
| 5    | trg_enrollments_capacity      | Checks the capacity after the whole statement.                    |

If a trigger raises an error, the whole statement is undone. When a student stops being Active, trg_students_status_cascade drops the enrollments, and the ENROLLMENTS triggers run again for those updates.

## Package trg_support_pkg: Public and Private Elements

| Element                                   | Public or Private | Why                                                            |
| ----------------------------------------- | ----------------- | -------------------------------------------------------------- |
| c_err_ constants                          | Public            | The triggers and tests compare SQLCODE with them.              |
| raise_error                               | Public            | The only way to raise an error, so all messages look the same. |
| set_maintenance_mode, is_maintenance_mode | Public            | Switch the mode and read it.                                   |
| error_text                                | Private           | Only raise_error needs the texts.                              |
| g_maintenance                             | Private           | Only set_maintenance_mode may change it.                       |


## Design Decisions

| Decision                             | Why                                                                        |
| ------------------------------------ | -------------------------------------------------------------------------- |
| No error number typed in a trigger   | All errors use trg_support_pkg.raise_error, so the messages look the same. |
| No COMMIT or ROLLBACK in a trigger   | The person who runs the statement decides.                                 |
| Capacity rule is a statement trigger | A row trigger cannot read its own table (ORA-04091).                       |
| Active is typed in the WHEN clause   | A WHEN clause cannot use a package constant.                               |
| FOLLOWS on trg_enrollments_score     | The order of the two BEFORE row triggers stays the same.                   |
| Grade and rounding from reg_util_pkg | Each rule is written once.                                                 |


## Results

| Check                                 | Result                                                                                       |
| ------------------------------------- | -------------------------------------------------------------------------------------------- |
| Capacity check                        | No rows, before and after the project.                                                       |
| Grade mismatches and formatting check | Same rows at the end as at the start, because the Go-Live test ends with a ROLLBACK.         |
| Go-Live test                          | G1 to G17 print PASS. G18 shows the data back to its original state with no audit rows left. |
| Trigger management                    | All eight triggers and trg_support_pkg are VALID and ENABLED.                                |



## README Questions

### Question 1

I put the capacity check in a row trigger and tested it with an INSERT ... SELECT, and Oracle raised ORA-04091 (table is mutating). A row trigger cannot read its own table during the statement, but the statement-level trigger runs after the statement is finished, so it can count the rows safely.

### Question 2

ALTER TRIGGER is DDL, and Oracle commits the transaction before and after DDL. In the Go-Live test it would save all the test changes and the ROLLBACK could not undo them, so the trigger management is in script 07.

### Question 3

I would keep them. The triggers only stop the statement with an error, but the package checks give a clear message, count the rejection and write it in REGISTRAR_LOG.

## Lessons Learned

Triggers protect the data whoever changes it, but they can only stop a statement with an error. I also learned that a row trigger cannot read its own table and that DDL commits the transaction.

## Challenges Faced

The hardest part was choosing the right level for each rule so that no row trigger reads its own table. I also had to write the Go-Live test with plain SQL and find every id with SQL.