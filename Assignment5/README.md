NAMES: UWINEZA NARADA ALICE
STUDENT ID: 29591
COURSE : PL/SQL
ASSSIGNMENT5:  REGISTRAR MODULE 2.0
Project Structure

The assignment contains the following files:

Assignment5/
│
├── 01_setup_and_baseline.sql
├── 02_reg_constants_pkg.sql
├── 03_reg_util_pkg.sql
├── 04_registrar_pkg.sql
├── 05_report_pkg.sql
├── 06_integration_test.sql
├── 07_package_management.sql
├── README.md
└── .pdf








PHASE 1

Why no package body? 
The package contains only constants, whose values are declared directly in the specification. 
No executable code is needed.

What happens when tuition changes? 
We update the tuition constant in the package specification and recompile it. Dependent program units may need to be revalidated or recompiled.

PHASE 3
Question 2 — Package Initialization
The initialization section of REGISTRAR_PKG runs automatically the first time the package is referenced in a database session. It initializes the session counters, records the session start time, 
retrieves the current semester from the COURSES table and displays a message showing that the package has loaded.

When I called the package a second time in the same session, the initialization section did not run again because the package was already loaded. 
The existing session counters and session information were retained unless explicitly reset.

When I opened a new database session and called the package again, the initialization section ran again. The session counters were initialized to zero, 
a new session start time was recorded, and the package displayed the current semester.

Question 3 – Phase 5: Transaction Rollback and Session Counters
No, the session counters did not return to their earlier values after executing ROLLBACK. This is because package variables are maintained in memory during the database session and are not controlled by database transactions. 
Therefore, ROLLBACK undoes database changes, such as enrollments and log records, but does not reset the package counters. 
The counters can only be reset by calling reset_session.

Question 4 – Phase 5: Package Body and Specification Changes
Changing a package body does not force dependent objects to be recompiled because the public interface in the package specification remains unchanged. However, changing the package specification can force dependent objects 
to be recompiled because it may affect the public procedures, functions, parameters, or data types they use. Oracle needs to revalidate those dependencies to ensure they still work correctly.


## 8. Integration Testing Results

I performed integration tests P1 to P15 to verify that the four packages worked together correctly and followed the registrar business rules.

- P1 – Successful Enrollment: Student 1010 was successfully enrolled in course 103 (CS202), confirming that the enrollment procedure works.

- P2 – Duplicate Enrollment: The system rejected student 1001's attempt to enroll in CS101 again because the student was already enrolled.

- P3 – GPA Eligibility: Student 1016 was rejected from CS501 because the student's GPA was below the required minimum of 3.0.

- P4 – Student Status: Student 1049 was rejected because the student's status was Suspended rather than Active.

- P5 – Course Capacity: My first attempt using student 1020 returned STUDENT NOT FOUND because that student did not exist in my database. I then used student 1001, and the system correctly rejected the enrollment because ENG101 was full.

- P6 – Invalid Course: The system rejected the enrollment attempt using course code XX999 because the course could not be found.

- P7 – Available Seats: Both versions of `seats_left`, using course ID 103 and course code CS202, returned 16 available seats.

- P8 – Score Recording: I recorded a score of 87.3, which was rounded to 87.5 and assigned grade B.

- P9 – Score Validation: The system rejected a score of 105 because it exceeded the permitted score range of 0 to 100.

- P10 – GPA Recalculation: The old and new GPA for student 1010 were both 3.50 because the recalculated GPA did not change.

- P11 – Tuition Calculation: The tuition function returned 2,100,000 RWF for student 1001 and 450,000 RWF for student 1010, based on their active enrolled credits.

- P12 – Session Summary: The session summary displayed 1 successful enrollment, 7 rejected enrollments, 1 saved score, 1 rejected score, and 0 GPA updates. 
The rejected enrollment count was higher than expected because I made additional test attempts.

- P13 – Session Reset: I called `reset_session` and printed the summary again. All session counters were successfully reset to zero.

- P14 – Private Function: I attempted to call `registrar_pkg.can_enroll` from outside the package. Oracle returned PLS-00302, confirming that the function is private.

- P15 – Rollback Verification: I executed `ROLLBACK` and checked the enrollment records and log entries. The test enrollment was removed, and the remaining log records were from earlier testing. 
The enrollment count was 66 rather than the expected 75, which differed from the assignment's expected database data.

Overall, the tests demonstrated that the packages could perform enrollment validation, score recording, GPA calculations, tuition calculations, reporting, session management, and transaction rollback.


Lessons Learned
1. Understanding PL/SQL Packages

I learned how to organize related procedures, functions, and constants into packages instead of creating many separate database objects. This makes the system easier to manage and maintain.

2. Package Specifications and Bodies

I learned the difference between a package specification and a package body. The specification contains the public elements that other programs can access, while the body contains their implementation and private routines.

3. Using Constants

I learned the importance of declaring fixed values in one package and reusing them throughout the system. This avoids repeating values and makes future changes easier.

4. Function Overloading

I learned how to create multiple versions of the same function using different parameter types, allowing the same functionality to be accessed in different ways.

Challenges I Faced

Different Test Results

Some of my test results differed from the expected assignment results because my database contained different records. For example, the available seats and tuition for student 1010 were different from the expected values. I had to investigate the actual database records instead of assuming the expected values were correct.

 --Missing Student Record

During the course capacity test, student ID 1020 could not be found in my database. I had to identify another suitable student, ID 1001, to test the course-full condition.

 --Transaction and Rollback Verification

I found it challenging to verify whether the rollback had successfully removed the test changes. I used SQL queries to check enrollment records and log entries after executing ROLLBACK.

 --Identifying Private Functions

I initially needed to understand how to verify that can_enroll was private. Calling it from outside the package produced the expected PLS-00302 error, confirming that it was not publicly accessible.