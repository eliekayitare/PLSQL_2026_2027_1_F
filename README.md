# Assignment 5 – Registrar Module 2.0

**Name:** Kalisa Jedidia  
**Student ID:** 29565  
**Branch:** `29565_kalisa_jedidia_assignment5`

## 1. Files in This Submission

- `01_setup_and_baseline.sql` – Creates or checks the log table and sequence, then runs the baseline queries.
- `02_reg_constants_pkg.sql` – Defines the constants used throughout the packages.
- `03_reg_util_pkg.sql` – Contains shared functions for grades, names, seats and currency formatting.
- `04_registrar_pkg.sql` – Handles student enrollment, score recording and GPA recalculation.
- `05_report_pkg.sql` – Contains tuition calculations, student transcripts and course reports.
- `06_integration_test.sql` – Runs the integration tests (P1–P15).
- `07_package_management.sql` – Handles package management and removes the old Assignment 4 objects.
- `29565_kalisa_jedidia_assignment5.pdf` – Contains the package code, test screenshots and completed test results.

## 2. How to Run

I used the `LECTURER` account in `XEPDB1`, with the data provided in the lecturer's setup guide.

Open SQL Developer and run the scripts using **F5 (Run Script)** in this order:

1. `01_setup_and_baseline.sql`
2. `02_reg_constants_pkg.sql`
3. `03_reg_util_pkg.sql`
4. `04_registrar_pkg.sql`
5. `05_report_pkg.sql`
6. `06_integration_test.sql`
7. `07_package_management.sql`

**Important notes:**

- Run the scripts in the correct order because some packages depend on others.
- The integration test ends with a `ROLLBACK`, allowing it to be run again without keeping the test changes.
- The ENROLLMENTS table should contain its original 75 rows before running the integration tests.
- Run `07_package_management.sql` last because it removes the old Assignment 4 functions and procedures.

## 3. Package Structure

The four packages work together as follows:

- **reg_constants_pkg:** Stores the fixed values used by the system, such as grade boundaries, GPA limits, tuition rates and enrollment statuses.
- **reg_util_pkg:** Provides reusable functions for calculating grades, rounding scores, retrieving student names, checking available seats and formatting currency.
- **registrar_pkg:** Handles enrollment, score recording and GPA updates. It also keeps track of session activity.
- **report_pkg:** Calculates tuition and generates student transcripts and course reports.

The packages are organised so that shared values and functions can be reused instead of repeating the same logic.

## 4. Public and Private Elements

Only routines that need to be accessed by other programs are placed in package specifications. Internal routines and variables remain in package bodies.

For example, `can_enroll` and `log_action` are private in `registrar_pkg`. This prevents other programs from bypassing the enrollment checks or directly changing the log records.

The session counters are also private because they should only be updated through the package's public procedures.

## 5. Implementation Summary

### Phase 0 – Setup and Baseline

The script checks whether `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` already exist before creating them. It also runs three queries covering tuition, grade distribution and existing database objects.

### Phase 1 – reg_constants_pkg

All fixed values are stored as named constants in one package. This makes the system easier to maintain because values can be changed in one place.

**Question 1: Why does this package have no body, and what would happen if the tuition rate changed?**

The package has no body because it only contains constants and does not need functions or procedures. If the tuition rate changes, I only need to update the constant in the specification and recompile it. Packages that depend on it may also need recompilation to use the updated value.

### Phase 2 – reg_util_pkg

This package contains reusable functions for grades, score rounding, student names, available seats and currency formatting. It also uses overloaded functions, allowing related operations to share the same function name with different parameters.

### Phase 3 – registrar_pkg

This package handles the main registration activities. It checks whether a student can enroll, records successful and rejected attempts, saves scores and recalculates GPAs.

It also maintains session counters for enrollments, rejections, saved scores and GPA updates.

**Question 2: When does the package initialization section run?**

The initialization section runs the first time the package is accessed in a database session. It does not run again in the same session because the package is already loaded. When a new session is opened, the initialization runs again.

### Phase 4 – report_pkg

This package provides tuition calculations, student transcripts and course reports. It reuses functions from `reg_util_pkg` to avoid repeating calculations.

### Phase 5 – Integration Testing and Package Management

The integration test runs P1–P15, displays the session summary and rolls back the test changes. The package management script checks package status and dependencies, recompiles the registrar package and removes the old Assignment 4 objects.

**Question 3: Why did the session counters keep their values after ROLLBACK?**

The counters are package variables stored in session memory, not table records. Therefore, `ROLLBACK` does not affect them. They keep their values until `reset_session` is called.

**Question 4: Why does changing a package body not invalidate other packages, while changing its specification can?**

Other packages depend on the specification because it defines the public elements they can access. Changing only the body does not change that interface, so dependent packages can remain valid. Changing the specification may affect how other packages use it, which can make them invalid and require recompilation.

## 6. What I Learned

Through this assignment, I learned how to organise related procedures and functions into packages, use public and private elements, work with overloaded functions and manage package dependencies.

I also gained a better understanding of package initialization, session variables and how transactions behave when `ROLLBACK` is used.

## 7. Challenges Faced

- **Missing enrollment records:** My table initially contained 70 instead of the expected 75 enrollments. I restored the missing records and checked the count before testing.
- **Existing log objects:** The log table and sequence already existed from Assignment 4, so I added checks to avoid creating them again.
- **Package compilation:** I had to adjust how I used `/` when compiling package specifications and bodies.
- **Integration testing:** I placed the rollback and session-counter checks carefully to verify that database changes were undone while the package counters remained unchanged.
