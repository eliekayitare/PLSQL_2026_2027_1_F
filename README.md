# Registrar Module 2.0 (Assignment 5)

**Student:** Kenny Niyonshuti (29367)  
**Course:** INSY 8311, AUCA  
**Database:** Oracle 26ai, schema `KENNYNIYONSHUTI1_SCHEMA_7LPYU`  
**Branch required by assignment:** `29367_kenny_niyonshuti_assignment5`

## Run order

Run `01_setup_and_baseline.sql` through `07_package_management.sql` in number order with Oracle SQL Developer's **Run Script** command and server output enabled. Use the lab schema with its original `STUDENTS`, `COURSES`, `ENROLLMENTS`, `ENROLLMENT_SEQ`, `EMPLOYEES` and `DEPARTMENTS` objects. The setup script only creates the log table and sequence if they do not exist. Script 06 makes test data changes inside a savepoint, prints the results, and rolls those changes back. Script 07 removes the old Assignment 4 standalone routines after checking package dependencies; run it only after the tests are satisfactory.

## Package dependencies and interfaces

`reg_constants_pkg` is a specification only. `reg_util_pkg` reads its constants. `registrar_pkg` calls both the constants and utility packages. `report_pkg` calls those two packages as well. There is no dependency from reports back to the registrar, so reports remain read only.

The public constants are in the `reg_constants_pkg` specification. `reg_util_pkg` publishes seven read-only functions (including the two overload pairs). `registrar_pkg` publishes the two enrollment overloads, score and GPA procedures, and two session-summary procedures. `report_pkg` publishes two tuition functions and two print procedures. `can_enroll` and `log_action` are private because callers should use the enrollment interface and cannot bypass its audit path. The five counters, session start time and semester are private package state because they are implementation details for one database session.

## Questions and design decisions

1. The constants package has no body because all of its elements are compile-time constants declared and initialized in the specification. If tuition changes, the specification must be replaced; dependent package bodies that reference it can become invalid and must be recompiled (Oracle may do this automatically on first use). The current rate is defined once.
2. The `registrar_pkg` initialization section runs at the first reference to that package in each database session. In my integration run, `registrar_pkg loaded for Fall 2024` appeared once before P1. P12, the post-rollback call and P13 reused the same start timestamp without printing the load message again. A separate session has its own package instance and therefore initializes again with fresh counters.
3. A `ROLLBACK` reverses table changes but does not rewind PL/SQL package memory. Therefore the counters still show the test calls after rollback until `reset_session` is called. Script 06 prints both states.
4. A package body change leaves the public contract intact, so objects compiled against its specification normally stay valid. Changing the specification can alter the interface or constants used by dependents, so Oracle can invalidate those objects and require recompilation.

## Verification performed

I ran scripts 01-07 through the Oracle SQL Developer extension against the saved hosted schema on 5 December 2026. The four package specifications and three bodies compiled without errors. The read-only utility functions ran in a `SELECT`. The ten tuition values from `report_pkg` equaled the SQL baseline; the Computer Science course distribution matched the Phase 0 query, including the two ungraded CS202 enrollments. The integration run returned the expected P1-P12 outcomes. Its starting counts were 75 enrollments and zero log rows. After rollback they were 75 and zero again. The package counters remained at 1 enrolled, 5 enrollment rejections, 1 score saved, 1 score rejection and 1 GPA update, then reset to zero. For P14 I ran the private call in a separate temporary worksheet and got `PLS-00302: component 'CAN_ENROLL' must be declared`. Script 07 showed no package dependency on an old routine, dropped the twelve old standalone objects and ended with seven valid package objects (four specifications and three bodies).

The class-repository URL is not present in this local folder, which currently is not a Git checkout. Clone the class repository, create the named branch, copy this `Assignment5` folder into it, make incremental commits by phase and push that branch only.

## Lessons and challenges

The package specification is the contract that other PL/SQL units compile against; the body can hide eligibility and audit details. Overloads must differ in argument type or count, and the course-code enrollment procedure delegates to the ID version to avoid duplicating rules. The most delicate test is transaction behavior: the audit rows roll back, while the package counters are session memory. The other practical challenge is keeping the SQL baseline independent of package constants so it can detect a package discrepancy.
