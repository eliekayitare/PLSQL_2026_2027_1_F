# Registrar Module 2.0 – Assignment 5

=================================================
course:INSY 8311 – Database Development with PL/SQL  
Institution:Adventist University of Central Africa (AUCA)  
Student Name:Icyiza Uwase Jessica  
Student ID:29759  
Database:Oracle Database – XEPDB1  
Schema:LECTURER
===============================================


## 1. Project Overview

Registrar Module 2.0 is a PL/SQL-based system developed to manage student course enrollment, score recording, GPA recalculation and tuition reporting.
The project reorganizes the original Registrar Module from Assignment 4 into four packages. This improves organization, code reuse, data consistency and control over which routines can be accessed externally.
The module uses shared constants, reusable utility functions, private helper routines, package-level session variables and cursor-based reporting.

## 2. Project Structure

The project contains the following scripts:

- `01_setup_and_baseline.sql` – Prepares the logging objects and produces the initial SQL baseline.
- `02_reg_constants_pkg.sql` – Defines the fixed values used throughout the module.
- `03_reg_util_pkg.sql` – Provides reusable utility functions and overloaded functions.
- `04_registrar_pkg.sql` – Handles enrollment, score recording, GPA recalculation and session tracking.
- `05_report_pkg.sql` – Calculates tuition and generates student and course reports.
- `06_integration_test.sql` – Tests the package functionality and business rules.
- `07_package_management.sql` – Checks package status, dependencies and retires the old standalone routines.

## 3. Package Architecture and Dependencies

The four packages work together to provide the functionality of the Registrar Module.

### 3.1 reg_constants_pkg

This package stores the fixed values used by the module, including grade boundaries, score limits, GPA values, tuition rate, 
status values and logging action names.It is used by the other packages to avoid repeating fixed values throughout the code.

### 3.2 reg_util_pkg

This package contains reusable functions such as `letter_grade`, `round_score`, `student_name`, `seats_left` and `format_rwf`.
It depends on `reg_constants_pkg` for shared values and provides utility functions used by the registrar and reporting packages.

### 3.3 registrar_pkg

This package manages student enrollment, score recording, GPA recalculation and session summaries.It uses `reg_constants_pkg` and 
`reg_util_pkg`. It also contains private routines for checking enrollment eligibility and recording actions in the log table.

### 3.4 report_pkg

This package calculates student tuition, prints student transcripts and generates course reports.It uses `reg_constants_pkg` for 
the tuition rate and `reg_util_pkg` for functions such as grade calculation, seat availability and currency formatting.

### 3.5 Dependency Summary

- `reg_constants_pkg` provides shared constants to the other packages.
- `reg_util_pkg` depends on `reg_constants_pkg`.
- `registrar_pkg` depends on `reg_constants_pkg` and `reg_util_pkg`.
- `report_pkg` depends on `reg_constants_pkg` and `reg_util_pkg`.

## 4. Public and Private Elements

### Public Elements

Public elements are declared in a package specification and can be accessed by other PL/SQL programs or SQL statements where permitted.

- `reg_constants_pkg`: Shared constants.
- `reg_util_pkg`: Reusable utility functions.
- `registrar_pkg`: Enrollment, score, GPA and session-management procedures.
- `report_pkg`: Tuition functions and reporting procedures.

### Private Elements

Private elements are declared only in a package body and cannot be called directly from outside the package.
The private elements in this project include internal helper routines and variables used to support package operations.
For example, `can_enroll` and `log_action` are private in `registrar_pkg` because they support internal enrollment and logging operations. Session counters, the session start time and the current semester are also private because they are implementation details rather than operations other programs need to call.
Keeping these elements private protects the package interface and prevents unnecessary external access.

## 5. Business Rules Implemented

The module follows the business rules defined in the assignment:

- Only active students may enroll.
- A student cannot enroll in the same course twice.
- Active enrollments cannot exceed the course capacity.
- Courses at the 500 level require a minimum GPA of 3.0.
- Scores must be between 0 and 100 and are rounded to the nearest 0.5.
- Letter grades are calculated from scores.
- GPA is recalculated according to the assignment formula.
- Enrollment, rejection, score and GPA changes are recorded in `REGISTRAR_LOG`.
- Package routines do not issue COMMIT or ROLLBACK.
- Tuition is calculated at RWF 150,000 per credit for active enrollments.

## 6. Testing and Verification

The project was tested using the provided SQL and PL/SQL scripts.

The testing process included:

- Verifying the logging table and sequence.
- Comparing tuition calculations with the Phase 0 baseline.
- Comparing Computer Science grade distributions with the Phase 0 query.
- Testing the utility functions and overloaded functions.
- Testing enrollment, score recording and GPA recalculation.
- Testing session counters and the package initialization section.
- Testing tuition and reporting functions.
- Verifying that the integration test transaction could be rolled back.
- Checking package validity and dependencies through Oracle data dictionary views.

**Actual testing observations:**  

All queries and PL/SQL statements executed during the development and testing of the Registrar Module compiled successfully.
The tests produced the expected results according to the requirements and business rules specified in the assignment.During development,
a few errors were encountered while writing and executing the queries and package code. These errors were identified, corrected successfully,
and the affected statements were executed again to confirm that they worked as expected.The final tests were completed successfully. The package
functions and procedures were tested to verify that they performed their intended operations, returned the expected results, and followed the 
defined business rules. Overall, the testing confirmed that the Registrar Module was functioning as expected.

## 7. Lessons Learned

Package Specifications and Bodies:I learned that specifications define publicly accessible elements, while package bodies contain their implementations.
Some packages required only specifications, while others needed both.
Public and Private Elements: I learned how public elements are accessible outside a package, while private elements, such as can_enroll and log_action, 
are restricted to internal use.
Package Dependencies: I learned how packages can reuse one another's public elements, reducing code repetition and improving maintainability
Overloading: I learned how to create functions with the same name but different parameters, such as student_name and seats_left.
Constants: I learned to centralize fixed values in reg_constants_pkg to avoid repetition and maintain consistency.
Package Initialization: I learned how initialization sections execute automatically when a package is first accessed
in a session, allowing initial setup operations.
Session State: I learned how package variables maintain session counters, track operations, and can be reset independently of database transactions.

## 8. Challenges Faced

During the development and testing of the packages, I encountered some challenges with package dependencies, function overloading,
cursor implementation, and compilation errors. I resolved them by reviewing my code, correcting syntax and parameter mismatches,and
compiling the packages again. I also tested the procedures and functions individually to ensure they returned the expected results. 
Another challenge was understanding how private elements, session counters, and package initialization worked. I addressed this by
reviewing the package structure and testing the routines to confirm their behavior.

## 9. README Questions

### Question 1: Why does reg_constants_pkg have no body, and what would have to be recompiled if the tuition rate changed?

A package body is unnecessary when a package only declares constants and does not contain executable functions or procedures.If the 
tuition rate changes, you change the constant in the package specification. Because the specification changes, dependent packages 
may become invalid and need recompilation.

### Question 2: When does the package initialization section run, and what happens when the package is called again in the same session and in a new session?

The initialization section executes the first time a package is referenced in a database session.
- First call in a session: initialization runs.
- Second call in the same session: initialization does not run again.
- First call in a new session: initialization runs again.
The package's session variables are initialized separately for each session.

### Question 3: After ROLLBACK, why did the session counters or did they not return to their earlier values?

Package variables are held in session memory, not stored as transactional table data.Therefore, ROLLBACK reverses
database changes such as enrollment and log inserts, but it does not automatically reverse changes to package counters.

### Question 4: Why does changing a package body not force dependent objects to be recompiled, while changing its specification can?

The specification defines the public interface that dependent programs use. Changing it may affect how those programs interact with 
the package, so dependent objects can become invalid.The body contains the implementation. If its public interface remains unchanged,
 dependent programs can continue using it without recompilation being required.

---

## 10. Conclusion

The project reorganizes the Registrar Module into four packages with defined responsibilities and interfaces. It demonstrates the use
 of PL/SQL packages, constants, overloading, private routines, package variables, initialization sections, cursors and database transaction
 management.The final implementation and test results are documented in the accompanying assignment report.