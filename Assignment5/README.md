-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================
# Assignment 5 – Registrar Module 2.0

**Author:** HABYARIMANA NSHUTI Remy  
**Student ID:** 20252SEN075  
**Course:** INSY 8311 – Database Development with PL/SQL  
**University:** Adventist University of Central Africa (AUCA)

## Execution order

Run the scripts in Oracle SQL Developer or SQL*Plus, in this order:

1. `01_setup_and_baseline.sql`
2. `02_reg_constants_pkg.sql`
3. `03_reg_util_pkg.sql`
4. `04_registrar_pkg.sql`
5. `05_report_pkg.sql`
6. `06_integration_test.sql`
7. `07_package_management.sql`

Run them using the schema that owns the existing `STUDENTS`, `COURSES`, `ENROLLMENTS`, `DEPARTMENTS`, and `REGISTRAR_LOG` tables.

## Package dependencies

- `reg_constants_pkg` is the central specification containing business-rule constants.
- `reg_util_pkg` uses `reg_constants_pkg` for grade boundaries and score rounding.
- `registrar_pkg` uses both `reg_constants_pkg` and `reg_util_pkg` for enrollment validation, scores, GPA and logging.
- `report_pkg` uses `reg_constants_pkg` for tuition and `reg_util_pkg` for formatting, grades and seats.

## Public and private elements

The package specifications expose only routines that other database programs need. `reg_util_pkg` exposes reusable read-only functions. `registrar_pkg` exposes enrollment, score, GPA and session procedures. `report_pkg` exposes tuition and reporting routines. The internal enrollment eligibility check, logging procedure and session counters remain private inside `registrar_pkg` because callers should not bypass the public interface or directly alter internal state.

## Phase 1 – README question 1

`reg_constants_pkg` has no body because it contains initialized constants only. If the tuition rate changes, update `c_tuition_rate` in the specification and recompile it. Dependent packages may become invalid and should be recompiled and checked.

## Phase 3 – README question 2

The package initialization section runs when the package is first referenced in a database session. It runs once per session, not on every procedure call. A different database session has a separate package instance and runs the initialization section again.

## Phase 5 – README question 3

A database `ROLLBACK` reverses transactional table changes, including enrollment and log inserts. Package variables are held in session memory and are not transactional, so rollback does not restore their previous values. The counters remain at their last assigned values unless `reset_session` is called.

## Phase 5 – README question 4

Changing only a package body does not normally invalidate callers because the public specification has not changed. Changing the specification can change public signatures or declarations, so dependent objects may become invalid and require recompilation.

## Testing record – complete after running the scripts

Record the actual Oracle output and screenshots from your own database. Do not report expected values as actual results until you have run and verified each test.

| Test | Actual result observed |
|---|---|
| Phase 0 baseline queries | Complete after execution |
| Package compilation | Complete after execution |
| Utility SELECT proof | Complete after execution |
| P1–P15 integration tests | Complete after execution |
| Package dependencies and recompilation | Complete after execution |
| Old standalone routine retirement | Complete after execution |

## Important schema compatibility check

The scripts use the Assignment 5 schema fields described in the assignment and earlier Registrar work, including `STUDENTS.status`, `STUDENTS.gpa`, `COURSES.max_students`, `COURSES.semester`, `ENROLLMENTS.status`, `ENROLLMENTS.score`, and `ENROLLMENTS.grade`. Confirm the exact column definitions in your Oracle schema before running. In particular, `ENROLLMENTS.grade` must store letter grades and `ENROLLMENTS.score` must store numeric scores. The course `semester` column must exist for the enrollment message.
