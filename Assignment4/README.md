# Assignment 4: The AUCA Registrar Module – Procedures and Functions

**Student:** Nsabimana Gervais  
**ID:** 29193  
**Course:** INSY 8311 – Database Development with PL/SQL  
**Branch:** 29193_Nsabimana_Gervais_assignment4

## Project Overview

This project implements a Registrar Module using PL/SQL stored procedures and functions to enforce business rules for student enrollment, grade recording, and GPA calculation. All operations go through the module and are logged for audit purposes.

## Module Organization

The Assignment4 folder contains the following files in execution order:

| File | Phase | Description |
|------|-------|-------------|
| `01_setup_and_baseline.sql` | Phase 0 | Creates REGISTRAR_LOG table and sequence, plus 3 baseline SQL queries |
| `02_functions.sql` | Phase 1 | Creates 5 helper functions (fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll) |
| `03_procedures.sql` | Phase 2 | Creates core procedures (pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa) |
| `04_batch_and_reports.sql` | Phase 3 | Creates batch procedures (pr_recalculate_all_gpas, pr_course_report) with cursors |
| `05_registration_day_test.sql` | Phase 4 | Integration test simulating Registration Day, ends with ROLLBACK |
| `<branch_name>.pdf` | Report | Complete project report with code, outputs, and test results |
| `README.md` | Documentation | This file |

## Design Decisions

### Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN
- **SQL compatibility**: BOOLEAN cannot be used directly in SQL SELECT statements in Oracle. VARCHAR2 allows calling the function from SQL like `SELECT fn_can_enroll(1001,101) FROM dual`.
- **Meaningful feedback**: VARCHAR2 allows returning specific error messages ('STUDENT NOT ACTIVE', 'COURSE FULL', etc.) rather than just TRUE/FALSE, helping the caller understand why enrollment was rejected.
- **If it returned BOOLEAN**: It could only be used in PL/SQL contexts (IF statements, assignments). Attempting to use `SELECT fn_can_enroll(...) FROM dual` would result in "PLS-00642: local collection types not allowed in SQL statements" or similar errors in some cases, or simply not be callable directly from SQL.

### Other Design Decisions
- **All procedures use pr_log_action**: Ensures consistent logging per Rule R8 (every enrollment, rejection, score change, GPA change is logged with USER and SYSDATE).
- **No COMMIT/ROLLBACK in procedures/functions**: Follows Rule R9 - the caller controls transaction management.
- **Functions don't modify data**: Ensures they can be safely called from SQL statements.
- **Use of %TYPE**: All parameters and variables use %TYPE for type safety and maintainability.
- **CREATE OR REPLACE**: Allows re-running scripts without dropping objects.
- **Cursors**: Used in Phase 3 as required - FOR loop cursor in pr_recalculate_all_gpas, explicit cursor (OPEN/FETCH/CLOSE) and parameterized cursor in pr_course_report.

## Business Rules Implemented
- **R1**: Only Active students can enroll
- **R2**: No duplicate enrollments in same course
- **R3**: Course enrollment cannot exceed max_students
- **R4**: 500-level courses (first digit of course number is 5) require GPA >= 3.0
- **R5**: Scores must be between 0-100, rounded to nearest 0.5
- **R6**: Letter grades A(>=90), B(>=80), C(>=70), D(>=60), F(<60)
- **R7**: GPA = average of graded scores / 25, rounded to 2 decimal places, max 4.00, only recalculated if student has at least one graded course
- **R8**: All actions logged to REGISTRAR_LOG with USER and SYSDATE
- **R9**: No COMMIT/ROLLBACK in functions/procedures

## Lessons Learned
- **Methodical approach**: Breaking the project into phases made complex requirements manageable.
- **Transaction control**: Understanding that procedures/functions must not commit is crucial for proper application design.
- **SQL/PL/SQL integration**: Functions callable from SQL need careful design (no DML).
- **Cursor mastery**: Different cursor types serve different purposes - implicit FOR cursors for simplicity, explicit cursors for more control.
- **Error handling**: Graceful handling with exceptions prevents module failures from breaking the whole system.

## Challenges Faced
- **Constructor/chaining logic**: Ensuring all business rules are checked in the correct order in fn_can_enroll.
- **GPA calculation precision**: Rounding to 2 decimal places and ensuring it never exceeds 4.00 required careful calculation.
- **Score rounding**: Rounding to nearest 0.5 (e.g., 87.3 → 87.5) needed multiplication/division by 2 with ROUND.
- **Testing without committing**: The Registration Day test using ROLLBACK was crucial to allow repeated testing.
- **Finding enrollment_id dynamically**: In the test, had to find enrollment_id for student 1010 in course 103 using SQL rather than hardcoding.
- **Cursor implementation**: Implementing both FOR loop cursor and explicit cursors with parameters correctly.

## How to Run
1. Connect to the database as RECTURER user
2. Run scripts in order: `01_setup_and_baseline.sql`, `02_functions.sql`, `03_procedures.sql`, `04_batch_and_reports.sql`
3. Run `05_registration_day_test.sql` to verify all functionality
4. All scripts use `CREATE OR REPLACE` so they can be re-run safely

## Testing
The module has been tested with the Registration Day test script which verifies all business rules and expected behaviors as specified in Phase 4.
