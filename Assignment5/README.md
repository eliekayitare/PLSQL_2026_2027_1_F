# NAMES: SEZERANO Pacific 
# ID: 29732
# PL/SQL assignment5

# PROJECT OVERVIEW

The registrar module 2.0 is a database application developed using oracle pl/sql package to manage important academic registration activities. The system helps manage student enrollment, course registration, score recording, gpa calculation and tuition reporting. It uses package to organize related functions and procedure into reusable and manageable units. The project also demonstrate package specification, package bodies, constants, function overloading, private routines and package dependencies. The main goal is to improve code organization, data consistency, and the management of academic records.

# PROJECT OBJECTIVES

Organize related PL/SQL procedures and functions into packages

Create shared constants for grades, scores, tuition, and status values

Manage student enrollment and score recording. Recalculate student GPAs

Generate tuition information, transcripts, and course reports

Test package integration and manage package dependencies

# Package Architecture

The project contains four PL/SQL packages.

# REG_CONSTANTS_PKG

Purpose:

Stores all fixed values used by the Registrar Module.

Examples include:

- Letter grade boundaries.
- Minimum passing score.
- Score range.
- Score rounding step.
- GPA divisor and maximum.
- Minimum GPA for 500-level courses.
- Tuition per credit.
- Student and enrollment status.
- Logging action names.

Public elements:

All constants declared in the package specification.

Private elements:

None.

Reason:

This package contains only constants. A package body is unnecessary because the package does not contain executable functions or procedures.

# REG_UTIL_PKG

Purpose:

Provides reusable functions shared by other packages.

Public functions:

- letter_grade(p_score)
- round_score(p_score)
- student_name(p_student_id)
- student_name(p_first_name, p_last_name)
- seats_left(p_course_id)
- seats_left(p_course_code)
- format_rwf(p_amount)

Private elements:

Any implementation-specific helper functions declared only inside the package body.

Reason:

The public functions are needed by other packages and SQL queries. Internal implementation details do not need to be exposed.

# REGISTRAR_PKG

Purpose:

Manages student enrollment, academic scores, GPA calculations and session activity.

Public procedures:

- enroll_student(p_student_id, p_course_id, p_message)
- enroll_student(p_student_id, p_course_code, p_message)
- record_score(p_enrollment_id, p_score, p_message)
- recalculate_gpa(p_student_id, p_old_gpa, p_new_gpa)
- print_session_summary
- reset_session

Private elements:

- can_enroll
- log_action
- Session counters.
- Session start time.
- Current semester variable.

Reason:

The eligibility check and logging routine are only needed internally. Hiding them prevents external programs from calling them directly.

The session variables are private because other programs should access session information through the public summary and reset procedures.

# REPORT_PKG

Purpose:

Provides financial and academic reports.

Public functions and procedures:

- tuition_for_student(p_student_id)
- tuition_for_credits(p_credits)
- student_transcript(p_student_id)
- course_report(p_department)

Private elements:

Any helper routines used only within the package body.

Reason:

Reporting routines are exposed to programs that need financial and academic information, while internal implementation details remain hidden.

# Package Dependencies

The packages depend on one another as follows:

1. REG_CONSTANTS_PKG provides the fixed values used by the other packages.
2. REG_UTIL_PKG uses REG_CONSTANTS_PKG and provides shared functions.
3. REGISTRAR_PKG uses REG_CONSTANTS_PKG and REG_UTIL_PKG for enrollment, scores and GPA.
4. REPORT_PKG uses REG_CONSTANTS_PKG and REG_UTIL_PKG for tuition calculations and reporting.

The constants package is the foundation because the other packages depend on its values.

# Testing and Verification

# Phase0 Setup and SQL Baseline

The first phase checks the database setup and prepares the original SQL results for comparison.

Three queries were used:

1. Tuition baseline for students 1001 to 1010.
2. Grade distribution for Computer Science courses.
3. Existing standalone functions and procedures in the database.

The REGISTRAR_LOG table and its sequence were also checked or created when missing.


# Phase1 REG_CONSTANTS_PKG

The constants package was created to centralize the fixed values used throughout the system.

This avoids defining the same value in multiple packages.

# Phase2 REG_UTIL_PKG

The utility package was created to provide reusable functions.

The functions were tested using SQL SELECT statements to confirm that they can be called directly from SQL.

Function overloading was also tested for student_name and seats_left.

# Phase3 REGISTRAR_PKG

The registrar package was implemented to handle enrollment, score recording, GPA recalculation and session monitoring.

Private routines were used for eligibility checking and database logging.

The package initialization section was used to record the session start time, obtain the current semester and print the package loading message.

# Phase4 REPORT_PKG

The reporting package was created to calculate tuition, prepare student transcripts and generate course reports.

The tuition results were compared with the Phase 0 SQL baseline.

The course report was also compared with the original Computer Science grade distribution query.

# Phase5 Integration Test and Package Management

The integration test checked the interaction of all four packages.

The tests covered successful enrollment, duplicate enrollment, GPA restrictions, inactive students, full courses, invalid course codes, seat availability, score validation, GPA recalculation, tuition and session summaries.

A rollback was performed to restore the database to its original state.

The package management script checked package validity, source lines, dependencies and recompilation. It also identified and removed the old standalone Assignment 4 objects after checking their dependencies.

# README Questions and Answers

# Question 1: Why does REG_CONSTANTS_PKG have no body, and what would have to be recompiled if the tuition rate changed next year?

REG_CONSTANTS_PKG has no body because it only stores constants. Constants are declared in the package specification, and there are no functions or procedures that require implementation.

If the tuition rate changes next year, I would update the tuition constant in the package specification.

Since the specification has changed, Oracle may invalidate dependent packages. I would therefore check and recompile the affected packages, especially REG_UTIL_PKG, REGISTRAR_PKG and REPORT_PKG where applicable.

This approach makes it easier to maintain fixed values because the tuition rate is defined in one place.

# Question 2: When does the package initialization section run, and what happens when the package is called again in the same session and in a new session?

The initialization section runs automatically the first time a package is referenced in a database session.

In REGISTRAR_PKG, initialization records the session start time, reads the current semester from the COURSES table and displays the package loading message.

When the package is called again in the same session, the initialization section does not execute again. The existing package variables and session counters retain their values unless reset_session is called.

When a new database session starts, the package gets a new session state. Its initialization section executes again, the counters start from zero and the session start time is recorded again.


# Question 3: After ROLLBACK, why do the session counters or database records go back or remain unchanged?

ROLLBACK reverses database changes made during the current transaction. This includes enrollment records, score changes, GPA changes and log records.

However, the session counters are package variables stored in memory. They are not database records, so ROLLBACK does not automatically reverse their values.

If reset_session is called before ROLLBACK, the counters remain zero because they were already reset.

If reset_session is not called, the counters retain the values they had before ROLLBACK.

This demonstrates the difference between database transactions and PL/SQL package session state.

My actual observation:
[Record what your session summary displayed after rollback, explaining whether reset_session had already been called.]

# Question 4: Why does changing a package body not normally require dependent objects to be recompiled, while changing its specification can?

The package specification defines the public interface that other programs use. It contains public functions, procedures, parameters and other exposed elements.

The package body contains the actual implementation and private routines.

When only the package body changes, the public interface remains the same. Therefore, dependent programs normally do not need to be recompiled.

However, when the package specification changes, the public interface may change. Other programs that depend on it may no longer be compatible, so Oracle can invalidate those dependent objects and require recompilation.

This is why keeping the package specification stable is important.

# Challenges Faced

During development, the following challenges were encountered or investigated:

1. Package organization: Separating public and private routines while maintaining the required interfaces.
2. Function overloading: Creating different versions of functions that Oracle can distinguish using their parameter types.
3. Database dependencies: Understanding how package specifications and bodies depend on one another.
4. Enrollment ID generation: Resolving ORA-01400 caused by inserting an enrollment without an ID. The existing ENROLLMENT_SEQ.NEXTVAL was used to generate the ID.
5. Column identification: Checking the actual database table structure to resolve invalid column references.
6. Transaction management: Understanding that database rollback does not reverse package session variables.
7. Package compilation: Checking compiler errors and ensuring the specifications and bodies are valid.

# Lessons Learned

Through this project, I learned:

How to organize PL/SQL programs using packages.
How package specifications and bodies work.
How to use constants to avoid repeating fixed values.
How to create public and private routines.
How to implement overloaded functions.
How to use explicit cursors, parameterized cursors and cursor FOR loops.
How to use package variables to maintain session information.
How to calculate grades, GPA and tuition.
How to check database dependencies.
How to manage transactions using COMMIT and ROLLBACK.
How to test database packages using integration tests.

# Conclusion

Registrar Module 2.0 reorganizes the original student registration system into four packages with clear responsibilities.

The new structure improves code reuse, protects internal routines, centralizes fixed values and supports academic and financial reporting.

The integration tests are used to verify that the packages work together and continue to follow the original business rules.

The final package management process ensures that the new package structure replaces the old standalone routines.

# Execution Order

Run the scripts in the following order on a freshly installed lab database:

00_setup_and_baseline.sql
01_reg_constants_pkg.sql
02_reg_util_pkg.sql
03_test_reg_util_pkg.sql
04_registrar_pkg.sql
05_report_pkg.sql
06_integration_test.sql
07_package_management.sql

All scripts should be executed using the correct Oracle schema and with the required database tables and sequences available.

