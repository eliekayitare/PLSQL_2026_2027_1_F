Assignment 6 – Guarding the Registrar Data (Triggers)

1. Introduction

This assignment focuses on using Oracle PL/SQL triggers to protect registrar database information, enforce business rules, validate data,
and maintain an audit trail of database changes.

2. Objectives

The main objectives of this assignment are:

--Create an audit table and sequence.

--Implement a support package for error handling and maintenance mode.

--Create triggers for data validation and protection.

--Track changes made to enrollment records.

--Implement an audit report in the existing reporting package.

--Test the triggers and verify that database rules are enforced

*Files Included

01_enrollment_audit.sql – Audit table and sequence setup.

02_trg_support_pkg.sql – Support package and error handling.

03_validation_triggers.sql – Row-level validation triggers.

04_audit_triggers.sql – Audit, cascade, capacity, and maintenance triggers.

05_report_pkg_audit.sql – Audit report package extension.

06_go_live_tests.sql – Final testing and verification.

Assignment6_Report.pdf – Assignment report with explanations and screenshots.


## Phase 0: Setup and SQL Baseline

Before writing any triggers, I ran the three baseline queries to measure the current state of the data.

* Query 1 (Grade mismatches):** [I got 13  rows]. This shows the number of enrollments where the stored grade does not match the score.
* Query 2 (Capacity check):** **0 rows returned.** This means there are currently no courses where the number of Active enrollments exceeds the `max_students` limit. An empty result is valid, as the data currently respects the capacity rules.
* Query 3 (Formatting check):** **0 rows returned.** This indicates that all existing student data is already clean; all emails are in lowercase, and all first/last names are in proper case (INITCAP). 

Phase 2 – Validation Triggers

Implemented BEFORE triggers to validate student information, enrollment records, scores, grades, and course capacity.

Phase 3 – Audit and Protection Triggers

Implemented triggers to record enrollment changes, update enrollment statuses when student statuses change, enforce course capacity, 
and control maintenance operations.

Phase 4 – Audit Report

Extended the existing reporting package with an audit report procedure to display enrollment changes and summarize INSERT, UPDATE, and DELETE operations.
Note for Phase 5 Testing:
Because Query 3 returned 0 rows, I know that the existing data is already clean. To prove that the `trg_students_validate` trigger works during the Phase 5 Go-Live test, I will need to rely on Test G2, which deliberately inserts messy data 
(e.g., 'jane', 'DOE', 'Jane.Doe@Email.com') 
to verify that the trigger successfully cleans it up to 'Jane', 'Doe', 'jane.doe@email.com'.

README Question 2 (ALTER TRIGGER is DDL): ALTER TRIGGER ... DISABLE/ENABLE performs an implicit COMMIT on the session's pending transaction. 
That's why trigger management is kept out of the Go-Live test script — the whole Go-Live test must run in one transaction and end with ROLLBACK. If you disabled a trigger mid-test, the ROLLBACK would not undo anything, breaking the G18 verification.

README Question 3 (redundant checks): Rules R3 (active student), R4 (capacity), R11 (GPA) are now 
enforced by triggers. The registrar_pkg procedures that duplicate these checks are now redundant for data integrity, but you should keep them to provide friendly error messages, keep business logic centralized for PL/SQL clients, and avoid a round-trip to the trigger failure. 
Remove only if you want minimal code and rely solely on trigger errors.


Lessons Learned

Understanding how database triggers work.

Using PL/SQL packages to organize reusable code.

Applying validation rules to protect database information.

Recording database changes using audit triggers.

Testing and debugging PL/SQL programs.

 Challenges Faced

Managing database users and schema permissions.

Locating database objects in the correct schema.

Compiling and extending existing packages.

Understanding different trigger timings and levels.

Testing triggers and correcting errors

