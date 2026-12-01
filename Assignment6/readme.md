# ASSIGNMENT 6 – TRIGGER-BASED REGISTRAR SYSTEM

**Student Name:** AISHA NIYODUSABA  
**Student ID:** 29557  
**Course:** INSY 8311 – Database Development with PL/SQL

## 1. Introduction

In this assignment, I worked on improving the Registrar System using PL/SQL triggers and packages. The main purpose was to make sure that the data entered into the database follows the required rules.

I used triggers to automatically check student information, enrollment details, scores, grades, course capacity and other database operations. I also created an audit system to keep track of changes made to enrollments.

## 2. Description of the SQL Files

### 01_setup_and_baseline.sql

This file prepares the database for the assignment.

It checks whether the ENROLLMENT_AUDIT table and its sequence already exist. If they do not exist, they are created.

It also contains three queries used to check the existing data:

- Checking whether stored grades match students' scores.
- Checking whether courses have more active enrollments than their maximum capacity.
- Checking whether student names and email addresses follow the required formatting.

### 02_trg_support_pkg.sql

This file creates the TRG_SUPPORT_PKG package.

The package contains error codes and procedures used by the triggers. It also manages maintenance mode.

Instead of writing different error messages inside every trigger, I used this package to keep the error handling in one place.

### 03_validation_triggers.sql

This file contains triggers responsible for validating information.

The triggers perform the following tasks:

- Format student names and email addresses.
- Check student email addresses and statuses.
- Set default enrollment dates and statuses.
- Prevent inactive students from enrolling.
- Check GPA requirements for 500-level courses.
- Validate scores and calculate the correct grades.
- Prevent direct grade changes.
- Prevent deleting courses that already have enrollments.
- Prevent reducing course capacity below the number of active enrollments.

### 04_audit_cascade_triggers.sql

This file contains triggers for auditing, cascading updates, capacity checking and maintenance mode.

The audit trigger records enrollment insertions, updates and deletions in ENROLLMENT_AUDIT.

The student status trigger automatically changes active enrollments to Dropped when a student's status changes from Active to another status.

The capacity trigger checks whether a course has exceeded its maximum number of active enrollments.

The maintenance trigger prevents changes to the ENROLLMENTS table when maintenance mode is enabled.

### 05_report_pkg_audit.sql

This file creates the REPORT_PKG package.

It contains functions for calculating tuition and procedures for displaying student transcripts, course reports and audit reports.

The tuition calculation uses the number of active course credits and the tuition rate defined in the constants package.

### 06_go_live_test.sql

This file contains tests used to check whether the triggers and reporting package work correctly.

It tests student validation, enrollment rules, GPA requirements, score validation, automatic grading, course capacity, maintenance mode and auditing.

The tests are performed inside one transaction. At the end, ROLLBACK is used to restore the database to its original state.

### 07_trigger_management.sql

This file is used to manage and verify the triggers.

It displays the triggers in the database, tests disabling and enabling the audit trigger, checks whether database objects are valid and enabled, and runs the baseline queries again.

## 3. Main Rules Implemented

The assignment covers the following rules:

1. Student names and email addresses are formatted correctly.
2. Only active students can enroll.
3. Students must meet the GPA requirement for 500-level courses.
4. Scores must be between 0 and 100.
5. Scores are rounded to the nearest 0.5.
6. Grades are calculated automatically from scores.
7. Grades cannot be changed directly.
8. Enrollment changes are recorded in the audit table.
9. Students who become inactive have their active enrollments dropped.
10. Course capacity cannot be exceeded.
11. Courses with enrollments cannot be deleted.
12. Maintenance mode prevents changes to enrollments.

## 4. Challenges Faced

One of the challenges I faced was understanding how different triggers interact with each other, especially when more than one trigger is activated by the same database operation.

I also had to understand how to prevent problems caused by querying a table while a row-level trigger is working on that same table.

Another challenge was making sure that the audit records correctly show the changes made to enrollment information.

Testing different conditions was also important because some operations should succeed while others should return errors.

## 5. Lessons Learned

Through this assignment, I learned how to create and manage PL/SQL triggers.

I also improved my understanding of:

- BEFORE and AFTER triggers.
- Row-level and statement-level triggers.
- Trigger execution and interaction.
- Custom application errors.
- Automatic validation of database information.
- Auditing database changes.
- Cascading updates between related tables.
- Testing database operations using transactions and ROLLBACK.
- Managing and checking database objects.

I also learned that triggers can help maintain data consistency by automatically enforcing rules whenever database operations are performed.

## 6. Conclusion

This assignment helped me understand how triggers can be used to control and monitor database operations.

The scripts are organised into separate files according to their responsibilities. Each file handles a particular part of the system, making the work easier to understand and manage.

Overall, I gained more practical experience in PL/SQL and learned how to use triggers to improve database validation, security and data consistency.