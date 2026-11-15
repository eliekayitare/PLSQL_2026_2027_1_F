ASSIGNMENT 4
The AUCA Registrar Module – Procedures and Functions.
Course: INSY 8311 – Database Development with PL/SQL.
NAMES: UWINEZA NARADA ALICE
STUDENT ID: 29591

Branch name: 29591_Narada_UWINEZA_Assignment4

Files

01_setup_and_baseline.sql	---Creates the log table and performs baseline queries.
02_functions.sql	        ---Contains the five helper functions.
03_procedures.sql	        ---Contains the seven main procedures.
04_batch_and_reports.sql	---Handles batch GPA recalculation and course reports.
05_registration_day_test.sql	---Tests the complete module during Registration Day.
PDF report	                ---Contains short comments, screenshots, and some of the challenges.

How to access my files

1. Open GitHub in a web browser.
2. Visit the class repository: github.com/eliekayitare/PLSQL_2026_2027_1_F.
3. Select your Assignment 4 branch.
4. Locate and open the Assignment4 folder.
5. Click any SQL file to view its contents.

Phase 0: Database Setup and Baseline Queries
The first phase establishes the logging structure required by the module.

The REGISTRAR_LOG table stores information about registration activities, rejected requests, score changes, and GPA updates. 
The REGISTRAR_LOG_SEQ sequence generates log IDs

Phase 1: Helper Functions
Five standalone functions are created:
- FN_LETTER_GRADE – determines a student's letter grade from a score.
- FN_STUDENT_NAME – retrieves a student's full name.
- FN_SEATS_LEFT – calculates the remaining seats in a course.
- FN_STUDENT_AVERAGE – calculates the average of a student's graded scores.
- FN_CAN_ENROLL – checks whether a student satisfies the enrollment requirements.

Phase 2: Core Procedures

- PR_LOG_ACTION – records activities in REGISTRAR_LOG.
- PR_ROUND_SCORE – rounds scores to the nearest 0.5.
- PR_ENROLL_STUDENT – validates and processes student enrollment.
- PR_RECORD_SCORE – validates, rounds, and records examination scores.
- PR_RECALCULATE_GPA – calculates and updates a student's GPA


Phase 3: Batch Processing and Course Reports
This phase introduces cursor-based processing.

PR_RECALCULATE_ALL_GPAS processes eligible students and recalculates their GPAs in batches.

PR_COURSE_REPORT generates course reports for a selected department or all departments. The report includes course information, instructor details, 
available seats, graded enrollment counts, average scores, and letter-grade distributions.

Phase 4: Registration Day Integration Test
The final phase tests the functions and procedures together using a registration-day scenario.

The test includes enrollment requests, score recording, GPA recalculation, course reporting, log verification, and database object validity checks.

A final ROLLBACK is executed to restore the database changes made during the test. Post-rollback queries are used to 
verify that the original records have been restored.


Challenges Faced During the Assignment
. Testing Enrollment Restrictions: Testing different enrollment scenarios was challenging because each student and course had different conditions. 
For example, we had to test an inactive student, a student with a low GPA, an already-enrolled student, a full course, and even IDs that did not exist.

. Restoring the Original Database Values: During Phase 4, we temporarily changed student 1049's status to Suspended and reduced course 115's capacity to 3 
to test the business rules. I had to carefully use ROLLBACK and verify that the original values were restored: student 1049 was Active, 
course 115 had a capacity of 35, and the enrollment count was back to 67.

.Finding the Correct Enrollment ID: During score testing, I initially used a placeholder instead of the actual enrollment ID. 
This caused a PL/SQL error because Oracle could not recognize the placeholder as a declared variable. 
I had to identify the actual enrollment ID and replace it before the test could run successfully.


Lessons Learned
1. I learned how to create and use PL/SQL functions and procedures to perform database operations.
2. I understood how to apply business rules to control student enrollment, validate scores, and calculate GPAs.
3. I learned how to use cursors to process multiple records and generate reports.
4. I improved my understanding of exception handling and how to manage rejected operations.
5. I learned how to use ROLLBACK to undo uncommitted changes and protect the original database records.
6. I gained practical experience testing and debugging PL/SQL code using Oracle SQL Developer.