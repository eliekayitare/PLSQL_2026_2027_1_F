AUCA Registrar Module – Assignment 4
____________________________________________________
Course: INSY 8311 – Database Development with PL/SQL
Student Name: Icyiza Uwase Jessica
Student ID: 29759
Branch_name: 29759_jessica_icyiza_Assignment4
__________________________________________________


##Overview

The AUCA Registrar Module is a database project developed using Oracle SQL and PL/SQL. Its purpose is to manage student enrollments, examination scores, GPA calculations and activity logging within the university database.

The project uses stored functions and procedures to enforce university business rules, prevent invalid database operations and maintain records of important changes.

The module is developed using the existing STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES and DEPARTMENTS tables, together with a newly created REGISTRAR_LOG table.

/*Project Objectives*/

The main objectives of this project are:

To enforce the university's enrollment rules.

To prevent duplicate student enrollments.

To ensure that courses do not exceed their maximum capacity.

To validate and round examination scores.

To calculate student GPAs according to the specified rules.

To record enrollment, score and GPA changes.

To use functions, procedures and cursors to automate database operations.

####Project Structure

The project is organised into five SQL scripts, each corresponding to a project phase.

File

Description

01_setup_and_baseline.sql

Creates REGISTRAR_LOG and its sequence and contains the three baseline SQL queries.

02_functions.sql

Contains the five helper functions.

03_procedures.sql

Contains the core procedures for logging, enrollment, scores and GPA updates.

04_batch_and_reports.sql

Contains batch GPA processing and course reports using cursors.

05_registration_day_test.sql

Tests the complete Registrar Module.

####4. Implementation by Phase

Phase 0: Setup and SQL Baseline

Objective: Prepare the database and examine its existing data.

Work completed:

Created the REGISTRAR_LOG table.

Created REGISTRAR_LOG_SEQ to generate unique log IDs.

Developed a capacity overview query.

Developed a GPA comparison query.

Developed a query to identify students waiting for grades.

Observation: The baseline queries showed the database's course capacity, highlighted differences between stored and calculated GPAs, 
and identified students with missing scores. Together, they provided an overview of the database before implementing the Registrar Module.

Phase 1: Helper Functions

Objective: Create reusable functions that retrieve information and validate enrollment conditions.

Functions developed:

fn_letter_grade

fn_student_name

fn_seats_left

fn_student_average

fn_can_enroll

Design decisions:Functions use RETURN to send back results, SELECT INTO to retrieve database values, and conditions 
(IF/ELSE) to check rules and make decisions. Exception handling manages errors, such as records that cannot be found. fn_can_enroll 
returns VARCHAR2 because it must provide messages explaining why enrollment is rejected; BOOLEAN values cannot be directly used in SQL SELECT statements.



Phase 2: Core Procedures

Objective: Develop procedures that perform the main Registrar Module operations.

Procedures developed:

pr_log_action

pr_round_score

pr_enroll_student

pr_record_score

pr_recalculate_gpa

Design decisions:IN parameters receive values, OUT parameters return results, and IN OUT parameters allow values to be received and modified. 
Procedures reused helper functions to avoid repeating code and keep the module consistent.



Phase 3: Batch Processing and Reports

Objective: Automate GPA recalculation for multiple students and generate course reports.

Procedures developed:

pr_recalculate_all_gpas

pr_course_report

Design decisions:  Cursor FOR loops process records automatically, while explicit cursors give control over opening, fetching and closing records. Parameterised 
cursors accept values to filter records, and CASE statements classify scores into letter grades (A–F).



Phase 4: Registration Day Integration Test

Objective: Test the complete module under different enrollment and score scenarios.

The integration test covers:

Enrollment requests.

Rejected enrollment requests.

Score validation and recording.

GPA recalculation.

Course reporting.

Activity log verification.

Database object validity.

The test concludes with ROLLBACK to restore the database to its original state.

###5. Design Decisions

The important decision I made was that I used VARCHAR2 messages to explain enrollment results, helper functions 
to avoid repeating logic, and cursors to process records efficiently.
 I also ensured that procedures followed the business rules and logged important changes for accountability.
Consider discussing:

-Why functions were used for calculations and validation.
I used functions for tasks that return one value without changing database records. Examples include calculating grades, 
available seats, averages and checking student eligibility. This makes them reusable in SELECT statements and other PL/SQL blocks. 
I also reused fn_seats_left in other program objects to avoid repeating the same logic.

-Why procedures were used for database modifications.
I used procedures for operations that change data, such as enrolling students, recording scores and updating GPAs. Procedures can per
form several actions and return information through OUT parameters, such as messages and old and new GPA values.

-Why VARCHAR2 was used instead of BOOLEAN for fn_can_enroll.
I used VARCHAR2 because it works better with SQL in the Oracle version I was using. It also provides a clear reason 
when a student cannot enroll, such as COURSE FULL or GPA TOO LOW, instead of only returning TRUE or FALSE.

-Why REGISTRAR_LOG_SEQ was used to generate log IDs.
I used a sequence to generate unique log IDs automatically and avoid duplicate numbers when multiple users insert records. 
Although sequences can leave gaps after a rollback, this does not affect the correctness of the log records.

-Why the procedures do not contain COMMIT or ROLLBACK.
I avoided using COMMIT and ROLLBACK inside procedures because transaction control should remain with the person running the program.
 This allows all operations to be rolled back together if something goes wrong.
 I demonstrated this in the Registration Day script, where one ROLLBACK undid all the changes.

-Why existing functions and procedures were reused instead of duplicating logic.
I reused existing functions and procedures to avoid repeating code and make the module easier to maintain. 
For example, I reused fn_letter_grade and pr_round_score when recording scores, 
and pr_recalculate_gpa when updating all student GPAs. This also helps keep the results consistent.

6. Lessons Learned

-The difference between functions and procedures.
I used functions for operations that return one value, such as checking available seats, and procedures 
for actions that modify data, such as enrolling students and updating GPAs. I observed this difference 
when testing the five functions in Phase 1 and the GPA procedure.

-How IN, OUT and IN OUT parameters work.
I used IN parameters to pass values into procedures, OUT parameters to return results, and IN OUT 
parameters when a value needed to be received and modified. For example, pr_round_score takes a 
score and returns its rounded value through the same variable.

-How to handle exceptions in PL/SQL.
I used exception handling to manage situations such as students or records not being found. I also 
learned that some operations, like UPDATE, require checking SQL%ROWCOUNT instead of using an exception. 
This helped prevent unexpected errors and provide clearer results.

-How to use cursors to process multiple records.
I used different types of cursors depending on the task. Cursor FOR loops made it easier to process 
multiple records automatically, while explicit and parameterized cursors gave me more control when 
generating course reports and counting grades.

-How to enforce business rules using PL/SQL.
I implemented the assignment's business rules in functions, procedures and database constraints to
 ensure that operations follow the required conditions.Testing rejected enrollment requests helped 
me confirm that the validation rules were working correctly.

-How to test and debug stored database objects.
I tested individual functions and procedures before running the complete Registration Day script. I 
used DBMS_OUTPUT, diagnostic queries, SHOW ERRORS and USER_OBJECTS to identify problems and check results. 
I also used ROLLBACK to make tests repeatable and verify that the database returned to its original state.


## 7. Challenges Faced

During the development, I faced several challenges, including handling enrollment IDs without creating duplicates, 
calling procedures with default and OUT parameters, and correcting column names after compilation errors. I also had 
difficulties with CASE statements when a grade was missing, handling invalid scores and missing records, and managing 
nested cursors.I addressed these issues by checking existing records, using named parameter notation, correcting errors
 in my code, checking `SQL%ROWCOUNT`, and resetting counters and closing cursors properly to ensure the results were accurate.

*Files in This Folder*
-01_setup_and_baseline.sql 
-02_functions.sql 
-03_procedures.sql 
-04_batch_and_reports.sql 
-05_registration_day_test.sql
-README.md
-29759_jessica_icyiza_assignment4.pdf


8. Conclusion

Overall, the assignment was a good learning experience that helped me understand how different PL/SQL 
concepts work together in a real database system. Although some parts were challenging, I was able to
 complete the module by following the requirements, testing each part and correcting errors along the 
way. The final results showed that the different functions and procedures worked as expected and that 
the business rules were properly implemented.