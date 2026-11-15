#  Assignment 4

**Course:** INSY 8311 – Database Development with PL/SQL  
**Student Name:** Aisha NIYODUSABA  
**Student ID:** 29557  
**University:** Adventist University of Central Africa (AUCA)

## 1. Project Overview

The AUCA Registrar Module is a database project developed using Oracle SQL and PL/SQL. Its purpose is to support student registration and academic record management.

The module handles student enrollment, course capacity, score recording, letter grades, GPA calculations, and registration activity logging.

The project uses PL/SQL functions and procedures to organise database operations and apply the required registration rules.

## 2. Project Structure

The project is organised into five SQL files:

- **01_setup_and_baseline.sql:** Creates the REGISTRAR_LOG table and its sequence. It also contains baseline queries for course capacity, GPA checking, and students waiting for grades.

- **02_functions.sql:** Contains five functions: `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, and `fn_can_enroll`.

- **03_procedures.sql:** Contains procedures for logging actions, rounding scores, enrolling students, recording scores, and recalculating individual student GPAs.

- **04_batch_and_reports.sql:** Contains the batch GPA recalculation procedure and the course report procedure. It also includes tests using positional and named parameter notation.

- **05_registration_day_test.sql:** Contains the Phase 4 registration day integration test, covering enrollment requests, score recording, GPA recalculation, reporting, logging, and rollback.

## 3. Design Decisions

### 3.1 Returning VARCHAR2 from fn_can_enroll

The `fn_can_enroll` function returns VARCHAR2 instead of BOOLEAN because it needs to provide readable messages explaining the enrollment result.

For example, it can return messages such as `ENROLLED`, `ALREADY ENROLLED`, `COURSE FULL`, or `STUDENT NOT ACTIVE`. VARCHAR2 also allows the function to be called from ordinary SQL queries.

### 3.2 Registration Logging

The project uses a `REGISTRAR_LOG` table to record important activities. These include successful enrollments, rejected enrollments, score changes, rejected score operations, and GPA updates.

A sequence named `REGISTRAR_LOG_SEQ` generates unique log IDs.

### 3.3 Transaction Management

The procedures do not contain internal COMMIT or ROLLBACK statements. This allows the person executing the procedures to control transactions and undo test changes when necessary.

## 4. Testing and Verification

The project includes tests for the main registration operations.

The tests cover:

- Letter grade calculation and student information functions.
- Course seat availability and enrollment eligibility.
- Successful and rejected enrollment requests.
- Score rounding and score validation.
- Individual and batch GPA recalculation.
- Course reports using different parameter styles.
- Registration activity log verification.
- Database object validity.
- Transaction rollback and database cleanup.

The Phase 4 integration test brings these operations together to simulate registration day activities.

## 5. Lessons Learned

During this assignment, I practised creating and using PL/SQL functions and procedures to organise database operations. I also learned how to use cursors, exception handling, parameter notation, and database transactions.

The assignment helped me understand how different database objects can work together to support a complete registration process.

## 6. Challenges Faced

One of the challenges was debugging SQL errors and making sure that queries returned the expected results. I also had to pay attention to enrollment conditions, score validation, GPA calculations, and the correct use of logging.

Testing the procedures and correcting errors helped me understand how to build and verify a PL/SQL application step by step.