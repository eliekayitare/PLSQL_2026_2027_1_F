# Assignment 4: The AUCA Registrar Module

Names: Nyakare Shania

Student ID: 29700

Branch: 29700_nyakare_shania_assignment4

Course: Database Development with PL/SQL

## Overview

This repository contains the database scripts and report for Assignment 4, which implements stored PL/SQL procedures, functions, cursors, and triggers to automate registrar operations and enforce university business rules (R1 to R9).

## Tables Used

* STUDENTS
* COURSES
* ENROLLMENTS
* EMPLOYEES
* DEPARTMENTS
* REGISTRAR_LOG

## Connecting to the Database

1. Open Oracle SQL Developer or VS Code.
2. Create or select your Oracle database connection.
3. Ensure you are connected to the correct pluggable database and schema.
4. Verify that the required schema tables exist before executing the scripts.

## How to Run the SQL Scripts

1. Run the scripts in sequential order from `01` to `05`.
2. Select the correct database connection.
3. Execute the scripts individually or step by step.
4. Review the outputs and log messages after each script completes.

## Files Included

* `29700_nyakare_shania_assignment4.pdf`: Complete report containing screenshots of script executions, outputs, and query explanations.
* `01_setup_and_baseline.sql`: Audit table creation, sequence setup, and initial baseline queries.
* `02_functions.sql`: Read-only utility functions (`fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll`).
* `03_procedures.sql`: Core transactional business procedures and score rounding logic.
* `04_batch_and_reports.sql`: Batch GPA recalculations and departmental course reporting using cursors.
* `05_registration_day_test.sql`: Integration test script simulating registration day within a transaction ending in a rollback.
* `readme.md`: Documentation for repository setup and execution.

## Testing Process

I tested the scripts sequentially from `01` to `05` in VS Code connected to the Oracle database. Any compilation or runtime errors were isolated, fixed in the script code, and re-run until all objects compiled with a valid status.

## Content Breakdown

* Phase 0: Setup, sequence creation, capacity analysis, GPA audits, and pending grade identification.
* Phase 1: Helper functions and inline SQL verification queries.
* Phase 2: Transactional procedures (`pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa`, `pr_round_score`, `pr_log_action`).
* Phase 3: Batch processing (`pr_recalculate_all_gpas`) and departmental course reporting (`pr_course_report`).
* Phase 4: Registration day simulation covering test cases T1 through T15, audit log checks, and final `ROLLBACK` execution.

## Notes

Certain statements modify database records and insert rows into the `REGISTRAR_LOG` audit table. The integration test script concludes with a rollback to keep baseline data clean and unchanged for repeated test executions.