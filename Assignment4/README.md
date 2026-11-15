                                AUCA Registrar Module – PL/SQL Assignment 4

 Project Overview

The AUCA Registrar Module is a PL/SQL project developed using Oracle Database 21c. Its purpose is to support student registration, examination score recording, GPA calculation, activity logging, and course reporting.

The project uses standalone PL/SQL functions and procedures to apply the required business rules and maintain accurate student and course records.
The implementation is divided into five phases, starting with database setup and baseline queries and ending with an integration test that checks the complete registration process.
The project contains the following files:

File                               Description

01_setup_and_baseline.sql          Creates the REGISTRAR_LOG table and sequence and performs the three baseline 
                                    queries.
02_functions.sql                   Creates and tests the five standalone helper functions.

03_procedures.sql                  Creates and tests the five core procedures.

04_batch_and_reports.sql           Implements batch GPA recalculation and course reporting using cursors.

05_registration_day_test.sql       Performs the Phase 4 integration test, verification queries, and final    
                                   ROLLBACK.

README.md                          Explains the project organisation, design decisions, lessons learned, and 
                                   challenges.
Assignment4.pdf                  Contains the assignment report, SQL code, test results, screenshots, and actual
                                   Phase 4 results.
How to Access and Run the Project

Accessing the Project

The project is stored in the GitHub repository provided for the assignment.

To access the project:

Open the GitHub repository in a web browser.

Locate the branch created for Assignment 4.

Open the Assignment4 folder.

The folder contains the five SQL scripts, this README file, and the PDF report.

Open or download the required files to view the source code and documentation.

 Running the SQL Scripts

The SQL scripts are executed using Oracle SQL Developer connected to the Oracle Database 21c XE instance.

Run the scripts in the following order:

01_setup_and_baseline.sql – creates the logging table and sequence and runs baseline queries.

02_functions.sql – creates and tests the helper functions.

03_procedures.sql – creates and tests the core procedures.

04_batch_and_reports.sql – creates and tests batch processing and course reports.

05_registration_day_test.sql – performs the final integration test and rollback verification.

Important: Execute the scripts in the listed order because later phases depend on database objects created in earlier phases.

 Requirements

To run the project, the following are required:

Oracle Database 21c XE.

Oracle SQL Developer.

Access to the assignment database tables and records.

The five SQL scripts contained in the Assignment4 folder.
 Implementation and Module Organisation

Phase 0: Database Setup and Baseline Queries

The first phase establishes the logging structure required by the module.

The REGISTRAR_LOG table stores information about registration activities, rejected requests, score changes, and GPA updates. The REGISTRAR_LOG_SEQ sequence generates log IDs.

Three baseline queries are also used to examine course capacity, identify GPA differences, and find students waiting for grades.

Phase 1: Helper Functions

Five standalone functions are created:

FN_LETTER_GRADE – determines a student's letter grade from a score.

FN_STUDENT_NAME – retrieves a student's full name.

FN_SEATS_LEFT – calculates the remaining seats in a course.

FN_STUDENT_AVERAGE – calculates the average of a student's graded scores.

FN_CAN_ENROLL – checks whether a student satisfies the enrollment requirements.

These functions provide reusable calculations and validation. They do not modify database records.

Phase 2: Core Procedures

Five procedures are implemented:

PR_LOG_ACTION – records activities in REGISTRAR_LOG.

PR_ROUND_SCORE – rounds scores to the nearest 0.5.

PR_ENROLL_STUDENT – validates and processes student enrollment.

PR_RECORD_SCORE – validates, rounds, and records examination scores.

PR_RECALCULATE_GPA – calculates and updates a student's GPA.

The procedures use the helper functions where necessary to avoid repeating validation and calculation logic.

Phase 3: Batch Processing and Course Reports

This phase introduces cursor-based processing.

PR_RECALCULATE_ALL_GPAS processes eligible students and recalculates their GPAs in batches.

PR_COURSE_REPORT generates course reports for a selected department or all departments. The report includes course information, instructor details, available seats, graded enrollment counts, average scores, and letter-grade distributions.

Phase 4: Registration Day Integration Test

The final phase tests the functions and procedures together using a registration-day scenario.

The test includes enrollment requests, score recording, GPA recalculation, course reporting, log verification, and database object validity checks.

A final ROLLBACK is executed to restore the database changes made during the test. Post-rollback queries are used to verify that the original records have been restored. 
Business Rules Implemented


During this assignment, I learned how to:

Create and manage database objects using Oracle SQL and PL/SQL.

Write standalone functions and procedures.

Use parameters with IN, OUT, and IN OUT modes.

Apply conditional statements to enforce business rules.

Use cursors to process multiple database records.

Validate student enrollment and examination scores.

Calculate averages and student GPAs.

Use sequences and logging tables to track database activities.

Test PL/SQL objects and check their validity.

Manage database transactions using ROLLBACK.

The assignment also helped me understand how individual functions and procedures can work together to implement a complete database module.
 Challenges Encountered

During implementation and testing, some challenges included:

Understanding the correct use of PL/SQL functions and procedures.

Handling different enrollment rejection conditions in the required order.

Applying score rounding and letter-grade rules correctly.

Calculating GPA without updating students who have no graded courses.

Using cursors for batch processing and course reports.

Interpreting test results and comparing actual results with expected results.

Verifying that the final ROLLBACK restored the original database records.

These challenges were addressed by reviewing the SQL statements, testing individual objects, checking execution messages, and verifying database records after each phase.

Why FN_CAN_ENROLL Returns VARCHAR2 Instead of BOOLEAN

The FN_CAN_ENROLL function returns VARCHAR2 instead of BOOLEAN because it is designed to be called from SQL statements and must provide readable results explaining whether a student is allowed to enroll.

It returns OK when all enrollment conditions are satisfied. If a condition is not satisfied, it returns a message explaining the reason for rejection, such as STUDENT NOT FOUND, STUDENT NOT ACTIVE, ALREADY ENROLLED, COURSE FULL, or GPA TOO LOW.

A BOOLEAN function returns only TRUE, FALSE, or NULL. However, in Oracle Database 21c, a PL/SQL BOOLEAN value cannot be used directly as a return value in a normal SQL SELECT statement.

Conclusion

The AUCA Registrar Module demonstrates the use of Oracle PL/SQL functions, procedures, cursors, sequences, and transaction management to support student registration activities.

The implementation covers enrollment validation, score processing, GPA calculation, activity logging, batch processing, and course reporting. The final integration test verifies how the different database objects work together and confirms that test changes can be reversed using ROLLBACK.
