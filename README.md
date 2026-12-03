
Name:NKINGI Welldone
 ID:20251IMA021
Assignment 5: Registrar Module 2.0 – Packages

---

## Project Overview
Assignment 5 refactors the Registrar Module from standalone PL/SQL subprograms into structured, modular database packages. This architecture improves encapsulation, code maintainability, and security by utilizing constants, private routines, overloading, and comprehensive exception handling.

---

## Script Execution Order & Files
To successfully initialize, build, test, and manage the Registrar Module, run the SQL scripts in the exact numerical order below using SQL Developer (**F5 / Run Script**):

1.01_setup_and_baseline.sql: Initializes the database schema, tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `REGISTRAR_LOG`), and baseline data.

2.02_reg_constants_pkg.sql: Creates the constant package defining global system parameters (status codes, grade scales, fees).

3.03_reg_util_pkg.sql: Implements utility routines including overloaded `seats_left` functions and RWF currency formatting.

4.04_registrar_pkg.sql: Implements core registrar operations including overloaded `enroll_student` procedures, score recording (`record_score`), GPA calculation (`recalculate_gpa`), session summary logging, and session reset.

5.05_report_pkg.sql: Implements reporting routines such as student tuition calculation (`tuition_for_student`).

6.06_integration_test.sql: Executes integration tests **P1 through P15**, verifying valid enrollments, business rule violations, exception handling, logging, session counters, private routine encapsulation, and transaction rollback verification.

7.07_package_management.sql: Performs package maintenance, lists specifications and bodies with source line counts, validates dependencies, recompiles bodies, safely retires old standalone subprograms, and outputs the final schema object summary.

---


### 1. Phase 1 Questions: Package Architecture & Constants

Question: Why is it beneficial to centralize status codes and configuration parameters into a dedicated constants package (`reg_constants_pkg`) rather than hardcoding them across multiple procedure bodies?

Answer: Centralizing constants eliminates magic numbers and hardcoded string literals across the application. If a business rule changes (e.g., modifying active enrollment status strings or tuition rates), it only needs to be updated in one centralized location (`reg_constants_pkg`), automatically propagating the changes across all dependent packages and ensuring schema-wide consistency.

### 2. Phase 3 Questions: Overloading & Encapsulation

Question: How does Oracle resolve overloaded subprograms (such as `enroll_student` accepting either a course ID number or a course code string), and what role do private routines play in package security?

Answer: Oracle resolves overloaded subprograms during compilation by inspecting the data types and number of parameters passed in the procedure call matching the available package signatures. Private routines (helpers defined in the package body but omitted from the package specification) enhance security and encapsulation by hiding internal helper logic from external callers, preventing unauthorized direct execution of internal checks.

### 3. Phase 5 Questions: Integration Testing & Session State
Question: Explain the behavior of package session state variables across multiple procedure calls and how a `ROLLBACK` statement impacts both database tables and in-memory package variables.

Answer: Package-level variables persist in server memory for the duration of the user session, allowing counters and session summaries to accumulate across multiple procedure calls until explicitly reset via `reset_session`. When a `ROLLBACK` is executed, database data modifications (such as table updates and inserts) are undone and reverted to their pre-transaction state. However, in-memory package state variables are **not** rolled back by a database `ROLLBACK` command; their values persist unless explicitly re-initialized or reset through package code.