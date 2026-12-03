# Student Name: Nadia Niyompano
# StudentId: 29124
# Branch: 29124_Nadia_Niyompano_assignment5
# Coursename & code: Database development PLSQL & INSY8311

# Registrar Module 2.0 – Packages

## 1. Project Overview
Registrar Module 2.0 reorganizes registrar operations into four PL/SQL packages. The project aims to centralize fixed values, provide reusable functions, hide internal helper routines, support enrollment by course ID or course code, maintain session summaries, and generate tuition and academic reports.

The project uses the existing `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` tables, together with `REGISTRAR_LOG`.

## 2. Project Structure
The `Assignment5` folder contains the following scripts:


* `01_setup_and_baseline.sql` :Prepares the log table if needed and captures the baseline SQL results. 
* `02_reg_constants_pkg.sql` : Creates the constants package specification. 
* `03_reg_util_pkg.sql` : Creates reusable utility functions and overloaded functions. 
* `04_registrar_pkg.sql` : Creates enrollment, score, GPA and session-management routines. 
* `05_report_pkg.sql` : Creates tuition functions and reporting procedures. 
* `06_integration_test.sql` : Runs the integration tests and verifies rollback behaviour. 
* `07_package_management.sql` : Inspects package status and dependencies, recompiles the body and retires old standalone objects. 

Run the scripts in numerical order in the lab database. Insert your own tested code and keep the actual output evidence with the report.

## 3. Package Dependencies
The packages have the following dependency design:

1. `reg_constants_pkg` is the central source of fixed business values, including grade boundaries, score limits, GPA values, tuition rate, status names and log action names.
2. `reg_util_pkg` uses the constants and provides shared functions such as grade conversion, score rounding, student-name formatting, available-seat calculation and currency formatting.
3. `registrar_pkg` uses the constants and utility functions to validate enrollment, record scores, recalculate GPA, log actions and maintain session counters.
4. `report_pkg` uses the constants and utility functions to calculate tuition and prepare student and course reports.

This structure reduces duplicated logic and makes the packages easier to maintain. Confirm the exact dependencies in your schema using `USER_DEPENDENCIES`.

## 4. Public and Private Elements
Public elements are declared in a package specification. Other PL/SQL blocks and database programs can call them through the package name. The public interface should contain only the routines that other programs need.

Private elements are declared only in the package body. They support the internal implementation and cannot be called directly from outside the package. In this project, `can_enroll` and `log_action` are private helpers in `registrar_pkg`. They are private because enrollment validation and logging are internal steps used by the public procedures. Hiding them protects the package interface from unnecessary exposure.

## 5. Phase 1 – Constants Package (README Question 1)
`reg_constants_pkg` has no body because the required package content consists of constant declarations in its specification. A package body is needed when implementation statements, private elements or initialization logic are required.

If the tuition rate changes, the constant in the package specification must be updated. Because the specification is a public package interface, dependent program units may be invalidated and may need recompilation. The package and its dependencies should be checked after the change.

## 6. Phase 3 – Package Initialization (README Question 2)
A package initialization section runs when Oracle first instantiates that package in a database session. It runs once for that package instance in that session, not every time a public procedure is called.

When the package is called again in the same session, its package state remains available and the initialization section does not normally run again. A new database session has a separate package instance and state, so initialization runs for that new session. Record the actual message and behaviour you observed in your own sessions here:

- Same-session observation: [enter your observation]
- New-session observation: [enter your observation]

## 7. Phase 5 – Rollback and Session State (README Question 3)
A database `ROLLBACK` reverses uncommitted transactional changes to database objects, such as enrollment rows and log rows. Package variables are session memory and are not transactional table data. Therefore, rollback does not automatically return package counters to their earlier values. The counters remain at the values reached during the test until `reset_session` is called or the database session ends.

Record your actual counter values after rollback here: [enter your observed output].

## 8. Package Dependencies and Recompilation (README Question 4)
Changing a package body while keeping its specification unchanged normally does not change the public interface used by calling program units. For this reason, dependent callers generally do not need recompilation merely because implementation details in the body changed.

Changing a package specification can change declarations, parameter lists, types or other public interface details. Dependent program units may then become invalid and need recompilation. Check object status and dependencies after making package changes.

## 9. Testing
The integration test covers the required cases P1–P15, including successful and rejected enrollments, overloaded `seats_left` calls, score validation, GPA recalculation, tuition, session counters, private routine visibility and rollback verification.

Do not report a test as passed until it has been run. Complete the following using the output from your own database:


The final rollback checks should confirm the enrollment count and the absence of test log rows, as required by the assignment.

## 10. Lessons Learned
Write your own examples of what you learned. You may discuss package specifications and bodies, public and private elements, constants, overloading, package state, initialization, cursors, transaction control and dependency management. Explain how you used each concept in this project rather than listing definitions only.

## 11. Challenges Faced
I have challenge to make a correct code in phase 3 so i dont show all output in report.
Also the challenge i see is how to finish all actual result but i don't have the table to show how the result looks like.

