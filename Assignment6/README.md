Assignment 6: Guarding the Registrar Data Triggers

Student:MBABAZI KEZA Fidelis  
Student ID: 20251SEN178  
Course:Database Development with PL/SQL 
Branch: 20251SEN178_MBABAZI_KEZA_Fidelis_assignment6

1. Files and How to Run Them

The assignment is organized into seven SQL scripts. Each script handles a particular phase of the project, and they should be executed in the order shown below.

| Order | File | Phase |
|---|---|---|
| 1 | 01_setup_and_baseline.sql | 0 |
| 2 | 02_trg_support_pkg.sql | 1 |
| 3 | 03_validation_triggers.sql | 2 |
| 4 | 04_audit_cascade_triggers.sql | 3 |
| 5 | 05_report_pkg_audit.sql | 4 |
| 6 | 06_go_live_test.sql | 5 |
| 7 | 07_trigger_management.sql | 5 |

Execution details

- Database tool used: SQL Developer
- Database connection:Lecture connection


2. Phase 0: Baseline Results

Before creating the triggers, I ran three SQL queries to check the existing condition of the registrar database.

| Query | Rows returned |
|---|---:|
| Grade mismatches | 13 |
| Courses over capacity | 0 |
| Formatting problems in STUDENTS | 0 |

What the results mean

The grade mismatch query returned 13 rows, showing that some existing enrollment records had letter grades that did not correspond to their scores.

The capacity query returned zero rows. This is a valid result because no course had more active enrollments than its maximum capacity.

The formatting query also returned zero rows, meaning that the student names and email addresses already followed the required formatting rules.

These results provided a baseline for comparing the database before and after implementing the triggers.

3. How the Triggers Work Together

The triggers work together to protect the STUDENTS, ENROLLMENTS and COURSES tables.

The `trg_students_validate` trigger checks student information before it is inserted or updated. It ensures that names and email addresses are properly formatted and that the student status is valid.

The `trg_enrollments_before_insert` trigger supplies missing enrollment dates and statuses. It also checks whether a student is active and whether the student meets the GPA requirement for a 500-level course.

The `trg_enrollments_score` trigger checks scores and ensures that letter grades are calculated correctly. It also prevents someone from changing a grade without changing the score.

The `trg_courses_protect` trigger protects courses from being deleted while enrollments exist and prevents the maximum capacity from being reduced below the number of active enrollments.

The `trg_enrollments_audit` trigger records enrollment INSERT, UPDATE and DELETE operations in the ENROLLMENT_AUDIT table.

The `trg_students_status_cascade` trigger handles changes to student status. When a student changes from Active to another status, their active enrollments are automatically changed to Dropped.

The `trg_enrollments_capacity` trigger checks course capacity after an enrollment statement has finished.

Finally, `trg_enrollments_maintenance` prevents changes to ENROLLMENTS whenever maintenance mode is enabled.

The `trg_support_pkg` package provides shared error codes, error messages and maintenance-mode functionality. The existing `reg_util_pkg` package is reused for score rounding and letter-grade calculations.

Firing Order for an INSERT on ENROLLMENTS

For an INSERT statement on ENROLLMENTS, the triggers work in the following order:

1. trg_enrollments_maintenance: This BEFORE STATEMENT trigger checks whether maintenance mode is enabled. It prevents the operation from continuing when maintenance mode is active.

2. trg_enrollments_before_insert:This BEFORE ROW trigger supplies missing enrollment values and checks the student's status and GPA requirements.

3. trg_enrollments_score: This BEFORE ROW trigger validates the score, rounds it and calculates the corresponding letter grade.

4. trg_enrollments_audit:This AFTER ROW trigger records the new enrollment in the audit table.

5. trg_enrollments_capacity: This AFTER STATEMENT trigger checks whether the course capacity has been exceeded.

The triggers use different timing and levels because some checks need to happen before an individual row is saved, while others need to examine the results of the entire SQL statement.

4. Design Decisions

The following are some of the design decisions made during implementation:

1. Centralized error handling:All trigger errors are handled through `trg_support_pkg.raise_error`. This keeps error messages consistent and avoids repeating error-handling code in different triggers.

2. Private maintenance flag:The maintenance-mode variable is kept private inside the package body. This ensures that it can only be changed through the package procedure.

3. Statement-level capacity checking:Capacity checking is performed after the statement because checking other rows of ENROLLMENTS inside a row-level trigger can cause the mutating-table error.

4. Score and grade validation: The `UPDATING'GRADE'` and `UPDATING'SCORE'` predicates help distinguish between changes to scores and changes to grades. This prevents grades from being changed independently.

5. Reusing existing packages: The triggers reuse `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade` instead of repeating calculations.

6. Identifying 500-level courses:Explain how your implementation identifies 500-level courses using the course code.]

5. Questions from the Assignment Brief

Question 1: Capacity Check Inside trg_enrollments_before_insert

My first attempt was to perform the course capacity check inside `trg_enrollments_before_insert`.

However, testing this approach with an INSERT ... SELECT statement produced the ORA-04091 mutating-table error.

This error occurs because a row-level trigger was trying to query the same ENROLLMENTS table that was currently being modified.

The solution was to move the capacity check into `trg_enrollments_capacity`, which is an AFTER STATEMENT trigger. At this level, the INSERT or UPDATE statement has finished, so the trigger can safely examine the enrollment records and check whether the course capacity has been exceeded.



Question 2: ALTER TRIGGER Is a DDL Statement

DDL stands for Data Definition Language. It includes statements that create, modify or remove database objects.

`ALTER TRIGGER` is a DDL statement because it changes the definition or status of a database trigger.

DDL statements cause an implicit commit in Oracle. This means that any pending uncommitted changes in the current session can be committed before the DDL operation is executed.

For this reason, trigger management is kept in a separate script instead of being included in the Go-Live test script. This allows the Go-Live tests to run within one transaction and be rolled back without trigger-management operations interfering with the transaction.

Question 3: Redundant Checks in Assignment 5

The triggers now enforce rules R3, R4 and R11 directly at database level.

This means that some checks previously performed inside `registrar_pkg` are now repeated:

- R3: Checking whether a student is Active before enrolling them.
- R4: Checking whether a course has available capacity.
- R11: Checking whether a student has the required GPA for a 500-level course.

These checks are now also enforced by the database triggers, even when someone makes changes using direct SQL statements.

Explain whether you would keep or remove the checks in registrar_pkg and why.

## 6. Go-Live Test Results

The Go-Live tests were designed to verify that the triggers enforce the registrar rules even when database changes are made using direct SQL statements rather than the procedures in `registrar_pkg`.

| Test | Expected Result | Actual Result |
|---|---|---|
| G1 | 71 rows updated; mismatch query returns 0 rows | Enter result |
| G2 | Jane / Doe / jane.doe@email.com / Active | Enter result |
| G3 | -20101 | Enter result |
| G4 | -20101 | Enter result|
| G5 | Today's date, status Active | Enter result |
| G6 | -20109 | Enter result |
| G7 | 1 enrollment set to Dropped | Enter result |
| G8 | -20102 | Enter result |
| G9 | Allowed | Enter result |
| G10 | -20103, insert undone | Enter result |
| G11 | -20107 | Enter result |
| G12 | 87.5, grade B | Enter result |
| G13 | -20104 | Enter result |
| G14 | -20105 | Enter result |
| G15 | -20106 | Enter result |
| G16 | -20108 | Enter result |
| G17 | I = 1, U = 73, D = 0 | Enter result |
| G18 | 75 enrollments, 50 students, course 115 back to 35, no audit rows | Enter result |

Go-Live observations
The Go-Live testing helped me verify how the triggers protect the registrar database when changes are made directly using SQL statements. The tests covered student validation, enrollment rules, course capacity, score and grade validation, auditing and maintenance mode.

The tests demonstrated how the database automatically corrects certain values, such as student names, email addresses, enrollment dates and letter grades. They also checked that invalid operations were rejected with the appropriate error codes. I observed that changing a student's status from Active to Suspended automatically affected their active enrollments by changing them to Dropped.

The audit trigger was also tested to confirm that INSERT, UPDATE and DELETE operations on ENROLLMENTS could be recorded. Finally, the rollback test was designed to confirm that the database returned to its original state, with 75 enrollments, 50 students, course 115 restored to 35 seats and no audit records remaining.

Overall, the Go-Live tests provided a way to verify that the triggers work together to enforce the registrar rules, even when users bypass the stored procedures and execute SQL statements directly.

7. Lessons Learned

Through this assignment, I learned how database triggers can automatically protect data without depending on users to follow specific procedures. I also understood the difference between row-level and statement-level triggers and why choosing the correct trigger timing is important. Working with the audit table helped me understand how database changes can be tracked and reviewed. Overall, this assignment improved my understanding of PL/SQL packages, triggers, error handling and database security.



8. Challenges I Faced

One of the main challenges I faced was understanding the correct timing and level for each trigger, especially when deciding which checks should be performed at row level and which should be performed at statement level. I also had to understand the ORA-04091 mutating-table error and why querying the ENROLLMENTS table from its own row-level trigger causes this problem. Another challenge was making sure that the triggers worked together correctly, particularly when changing a student's status caused updates to their enrollments. I addressed these challenges by reviewing the errors, checking the trigger logic and testing the scripts step by step until I understood how the different database objects worked together.