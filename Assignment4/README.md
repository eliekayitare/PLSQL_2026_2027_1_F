# Registrar Module – PL/SQL Assignment 4

## 1. Project Overview

The Registrar Module is a database application developed using Oracle PL/SQL to support student registration and academic record management. It provides functions and procedures for checking student eligibility, enrolling students in courses, recording examination scores, calculating student GPAs, and generating course reports. The module also maintains a log of important registration activities to support tracking and monitoring.

## 2. Project Files

The assignment is organised into five SQL scripts:

1. **01_setup_and_baseline.sql** – Creates the registrar log table and sequence and performs the baseline queries.
2. **02_functions.sql** – Contains the functions used for letter grades, student names, available seats, student averages, and enrollment eligibility.
3. **03_procedures.sql** – Contains procedures for logging actions, rounding scores, enrolling students, recording scores, and recalculating GPAs.
4. **04_batch_and_reports.sql** – Contains the batch GPA recalculation procedure and the course report procedure.
5. **05_registration_day_test.sql** – Performs the registration day integration test, verifies the results, and rolls back the test changes.

## 3. Design Decisions

I used `VARCHAR2` as the return type for `fn_can_enroll` because the function needs to communicate more than a simple yes-or-no result. It returns `'OK'` when a student is eligible to enroll, or a specific message explaining why enrollment is rejected, such as `'GPA TOO LOW'` or `'COURSE FULL'`.

## 4. Testing and Results

The following results were observed during testing:

- All 12 functions and procedures were valid in Oracle SQL Developer.
- The batch GPA procedure processed 50 students in the default test, with 50 changed and 0 unchanged.
- When the minimum number of graded courses was set to 3, the procedure processed 6 students, with 0 changed and 6 unchanged.
- The Computer Science course report displayed 10 courses and 56 graded enrollments, with an average score of 84.95.
- The registration integration test accepted 1 enrollment request and rejected 6.
- Two score attempts were successful and two were rejected.
- Two GPA updates were recorded during the integration test.
- The integration test completed successfully and executed `ROLLBACK`.
- After rollback, the database had 75 enrollments and 50 pre-existing registrar log records.

## 5. Challenges Faced

One of the main challenges I faced was understanding how to use cursors in PL/SQL, especially the explicit outer cursor and the parameterized inner cursor used in the course report. I also had to learn how to execute and test procedures correctly in Oracle SQL Developer and interpret the output.

## 6. Lessons Learned

Through this assignment, I learned how functions and procedures work together in a PL/SQL application. I also gained practical experience using `IN`, `OUT`, and `IN OUT` parameters, processing records with cursors, and using `ROLLBACK` to undo test changes and preserve the original database records.

## 7. Conclusion

This assignment helped me put into practice the concepts of Oracle PL/SQL by developing and testing a Registrar Module. I successfully implemented the required functions, procedures, batch processing, and reporting features. Through the integration test, I was able to verify the main operations and use rollback to ensure that the test changes did not remain in the database.