# Assignment 5: The AUCA Registrar Module 2.0

Names: Nyakare Shania

Student ID: 29700

Branch: 29700_Nyakare_Shania_assignment5

Course: Database Development with PL/SQL

## Overview

This repository contains the database scripts and report for Assignment 5. It rebuilds the Registrar Module of Assignment 4 as four PL/SQL packages. A test script proves that the business rules (R1 to R10) still work, and a management script removes the old standalone objects.

## Prerequisites

- Oracle Database 21c XE is running and the database XEPDB1 is open.
- Oracle SQL Developer or VS Code with the Oracle SQL Developer extension.
- The starter tables are loaded: STUDENTS, COURSES, ENROLLMENTS (75 rows), EMPLOYEES, DEPARTMENTS.
- Connect to localhost, port 1521, service XEPDB1, user lecturer.

## How to Run

Run each script with Run Script (F5), in this order. Each package uses the ones before it.

| Order | Script                    | Phase   |
| ----- | ------------------------- | ------- |
| 1     | 01_setup_and_baseline.sql | Phase 0 |
| 2     | 02_reg_constants_pkg.sql  | Phase 1 |
| 3     | 03_reg_util_pkg.sql       | Phase 2 |
| 4     | 04_registrar_pkg.sql      | Phase 3 |
| 5     | 05_report_pkg.sql         | Phase 4 |
| 6     | 06_integration_test.sql   | Phase 5 |
| 7     | 07_package_management.sql | Phase 5 |

Notes:

- Test P14 is commented out in script 06 so the script runs without errors. To take the PLS-00302 screenshot, remove the comment marks, run that block alone, then put the comment marks back.
- Script 07 drops all standalone functions and procedures of the schema, so run it last.
- Columns used: STUDENTS (student_id, first_name, last_name, gpa, status), COURSES (course_id, course_code, course_name, credits, department, max_students, semester), ENROLLMENTS (enrollment_id, student_id, course_id, score, grade, status).

## What Each Script Does

| Script                | What it does                                                                                     |
| --------------------- | ------------------------------------------------------------------------------------------------ |
| 01_setup_and_baseline | Creates REGISTRAR_LOG and its sequence if they are missing. Runs three baseline queries.         |
| 02_reg_constants_pkg  | Keeps every fixed value in one place (grades, rounding, GPA, tuition rate, status, log actions). |
| 03_reg_util_pkg       | Helper functions: letter_grade, round_score, student_name, seats_left, format_rwf.               |
| 04_registrar_pkg      | Enroll a student, save a score, recalculate GPA, and keep session counters.                      |
| 05_report_pkg         | Tuition for a student, student transcript, and course report.                                    |
| 06_integration_test   | Tests P1 to P15 in one transaction, then ROLLBACK and proof.                                     |
| 07_package_management | Package status, dependencies, recompile, and drop of the old objects.                            |


## Package Dependencies

| Package           | Uses                            |
| ----------------- | ------------------------------- |
| reg_constants_pkg | Nothing (specification only)    |
| reg_util_pkg      | reg_constants_pkg               |
| registrar_pkg     | reg_constants_pkg, reg_util_pkg |
| report_pkg        | reg_constants_pkg, reg_util_pkg |

registrar_pkg and report_pkg do not use each other.

## Public and Private Elements

| Package           | Public                                                                                           | Private                                                                                   | Why private                                                                                        |
| ----------------- | ------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| reg_constants_pkg | All constants                                                                                    | None                                                                                      | -                                                                                                  |
| reg_util_pkg      | All 7 functions                                                                                  | None                                                                                      | -                                                                                                  |
| registrar_pkg     | enroll_student (2 versions), record_score, recalculate_gpa, print_session_summary, reset_session | can_enroll                                                                                | It is only a check. Everyone must use enroll_student, so no one can skip the log and the counters. |
| registrar_pkg     | -                                                                                                | log_action                                                                                | Only this package writes to REGISTRAR_LOG.                                                         |
| registrar_pkg     | -                                                                                                | The 5 counters (g_enrolled, g_rejected, g_scores_saved, g_scores_rejected, g_gpa_updates) | Only the public procedures should change them.                                                     |
| registrar_pkg     | -                                                                                                | g_start, g_semester                                                                       | They are set once at the start of the session.                                                     |
| report_pkg        | All 4 routines                                                                                   | None                                                                                      | -                                                                                                  |


## Design Decisions

- No fixed value is typed inside the packages. They all come from reg_constants_pkg.
- No COMMIT or ROLLBACK inside any package (R9). Only the test script uses ROLLBACK.
- The course code versions of enroll_student and seats_left only find the course id, then call the id version. Each rule is written once.
- Public functions only read data, so they work inside a SELECT. Anything that changes data is a procedure.

## README Questions

### Question 1: Why does reg_constants_pkg have no body? What must be recompiled if the tuition rate changes?

A body is only needed for code, and this package only holds constants, so it has no body. If the tuition rate changes, I edit the specification and recompile reg_util_pkg, registrar_pkg and report_pkg, because they become INVALID.

### Question 2: When does the initialization section run?

It runs once for each session, the first time registrar_pkg is used. In the same session a second call did not print the message again, but in a new session it ran again and printed registrar_pkg loaded for the semester.

### Question 3: After the ROLLBACK, did the counters go back?

No, they stayed the same until I called reset_session. The counters are package variables kept in session memory, and ROLLBACK only undoes INSERT, UPDATE and DELETE.

### Question 4: Why does a new body not recompile the callers, but a new specification can?

The callers depend on the specification, which is the public part of the package. A new body leaves it unchanged so the callers stay VALID, but a new specification can change it so the callers become INVALID.

## Lessons Learned

Keeping every fixed value in one package makes changes easy and safe, because I edit one place and recompile. I also learned that overloaded functions need different numbers or types of parameters, and that package variables follow the session, not the transaction.

## Challenges Faced

The hardest part was making the course code version of enroll_student reuse the id version, so each rule is written only once. I also had to follow R9 and still prove the ROLLBACK in one transaction, and replace every typed value like 25, 150000 and 0.5 with a constant.