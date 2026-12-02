# Assignment 6 – Guarding the Registrar Data

**Course:** INSY 8311 – Database Development with PL/SQL  
**Student ID:** 28954  
**Name:** Inema Laure

## 1. Introduction

This assignment is about using PL/SQL triggers to protect registrar data. The triggers automatically check changes made to the database, help prevent incorrect data and keep records of important changes.

## 2. Files and Execution Order

The SQL files should be executed in this order:

1. `01_setup_and_baseline.sql` – Creates the audit table and checks the existing data.
2. `02_trg_support_pkg.sql` – Creates the package used by the triggers.
3. `03_validation_triggers.sql` – Creates the validation triggers.
4. `04_audit_cascade_triggers.sql` – Creates the audit, cascade and capacity triggers.
5. `05_report_pkg_audit.sql` – Creates the audit report package.
6. `06_go_live_test.sql` – Tests the triggers.
7. `07_trigger_management.sql` – Tests enabling and disabling triggers.

## 3. What the Triggers Do

The project uses eight triggers:

- `TRG_STUDENTS_VALIDATE` – Checks student names, email addresses and status.
- `TRG_ENROLLMENTS_BEFORE_INSERT` – Checks student and course requirements before enrollment.
- `TRG_ENROLLMENTS_SCORE` – Checks scores and assigns the correct grade.
- `TRG_COURSES_PROTECT` – Protects courses that have enrollments.
- `TRG_ENROLLMENTS_AUDIT` – Records changes made to enrollments.
- `TRG_STUDENTS_STATUS_CASCADE` – Updates enrollments when a student's status changes.
- `TRG_ENROLLMENTS_CAPACITY` – Checks course capacity after enrollment changes.
- `TRG_ENROLLMENTS_MAINTENANCE` – Controls changes when maintenance mode is enabled.

## 4. Trigger Order for an Enrollment Insert

When a new enrollment is inserted:

1. The maintenance trigger checks whether changes are allowed.
2. The before-insert trigger checks the student and course requirements.
3. The score trigger checks the score and assigns the grade.
4. The audit trigger records the change.
5. The capacity trigger checks the course capacity after the statement.

## 5. Baseline Results

My initial checks returned:

| Check | Number of rows |
|---|---:|
| Grade mismatches | 13 |
| Courses over capacity | 0 |
| Student formatting issues | 0 |

The capacity and formatting checks did not find any problems.

## 6. Trigger Management Results

I tested disabling `TRG_ENROLLMENTS_AUDIT`, updating an enrollment and checking the audit table. No audit row was created during the test. I then rolled back the update and enabled the trigger again.

The package `TRG_SUPPORT_PKG` and its body were valid. However, `TRG_STUDENTS_VALIDATE` showed as **ENABLED INVALID**, so it still needs to be checked and fixed.

## 7. Questions

**1. Why is the capacity check statement-level?**

It needs to check other rows in the ENROLLMENTS table. Doing this in a row-level trigger can cause the mutating-table error.

**2. Why is ALTER TRIGGER a DDL command?**

It changes the database structure by enabling or disabling a trigger. DDL statements also cause an automatic commit in Oracle.

**3. Which checks in registrar_pkg may become unnecessary?**

Some checks may overlap with the triggers, such as checking student status, course capacity and GPA requirements. The triggers protect the tables even when someone does not use the package.

## 8. Lessons and Challenges

I learned how triggers can protect database records automatically. I also learned the difference between row-level and statement-level triggers.

One challenge I faced was: **[Write about a problem you experienced and how you solved it.]**

## 9. Conclusion

This assignment helped me understand how triggers can improve data accuracy and keep track of changes in a database. I also learned how to test, enable and disable triggers.

