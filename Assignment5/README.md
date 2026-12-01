# AUCA Registrar Module 2.0 - Assignment 5

Student: Davy Karl Karuranga  
Student ID: 29197  
Course: INSY 8311 - Database Development with PL/SQL  
Branch: `29197_davy_karuranga_assignment5`

## Project overview

This project reorganizes the standalone Registrar Module from Assignment 4 into four Oracle PL/SQL packages. It keeps the same database tables and registrar log, while adding package constants, overloaded functions, private helpers, session counters, tuition and transcript reports.

## Files and execution order

1. `01_setup_and_baseline.sql`: check or create the log table and sequence and run three baseline queries.
2. `02_reg_constants_pkg.sql`: define shared constants in a specification-only package.
3. `03_reg_util_pkg.sql`: build read-only utility functions and overloads.
4. `04_registrar_pkg.sql`: build private enrollment checks and logging, public operations, and session state.
5. `05_report_pkg.sql`: calculate tuition and print reports.
6. `06_integration_test.sql`: run P1 to P13 and P15 in a transaction with `rollback`; P14 must be run separately to capture its intended compilation error.
7. `07_package_management.sql`: inspect package status and dependencies, recompile and remove old standalone objects after confirming dependencies.

Run in Oracle SQL Developer connected to the class schema in XEPDB1. Use **F5** to run a whole SQL script. Enable Script Output or `set serveroutput on` to view DBMS_OUTPUT.

## Package design

`reg_constants_pkg` stores rule values once and has no package body because it contains constants but no executable routines. `reg_util_pkg` makes shared calculations publicly available. Oracle selects an overloaded function from the number and datatype of its arguments; versions with identical single `NUMBER` inputs would be ambiguous.

`registrar_pkg` exposes enrollment, score, GPA and session procedures. The eligibility check `can_enroll`, audit writer `log_action`, counters, semester and session start remain private so callers cannot bypass the public interface. `report_pkg` depends on the constants and utility packages to calculate tuition and generate transcripts and reports.

## Design decisions

A public function returns a value that can be used in SQL. The two `enroll_student` overloads let a user supply a numeric course ID or text course code, but both ultimately use one enrollment process. No package routine commits or rolls back database changes; the caller manages the transaction. Session counters are stored as package variables, not as database records.

## README questions to review after testing

**Q1 - Constants and recompilation.** `reg_constants_pkg` has only a specification because it needs no executable package body. Changing the tuition constant changes the specification and can invalidate dependent packages, which should then be recompiled and retested.

**Q2 - Initialization.** A package initialization section runs the first time its package is referenced in a database session. Check whether its message appears only on the first call and then compare with a fresh connection. Add your actual observations to the report after testing.

**Q3 - Rollback and session counters.** `rollback` reverses database changes but does not reverse PL/SQL package variable changes. The session counters stay changed until they are reset or the session ends. To observe this, call the summary after rollback **before** calling `reset_session` in a separate test.

**Q4 - Dependencies.** Recompiling a package body generally preserves its public interface. Changing a package specification may invalidate other database objects that depend on it, so they can require recompilation.

## Testing and submission

The SQL scripts and test table provide expected behavior from the assignment instructions; actual Oracle results must be captured from the class database. Check that the test finishes with 75 enrollments and no test log rows, and confirm the four packages compile before retiring the old objects. Add your genuine test observations and screenshots to the PDF report.

Use the existing class repository. Create branch `29197_davy_karuranga_assignment5`, commit by phase, and push only that branch. Do not push to `main` or open a pull request.
