
NAMES: NIYOYITA Larissa Daniella 
ID: 29556

PL/SQL Assignment4

---

## 1. Project Overview

The AUCA Registrar Module is a database development project designed to automate student registration, academic score management and GPA recalculation using Oracle PL/SQL.

The project addresses common problems that may occur when university registration activities are performed manually through SQL statements. These problems include duplicate student enrollments, exceeding course capacity, recording invalid scores and making changes to student GPAs without maintaining proper records.

To address these challenges, the project introduces a collection of stored functions and procedures that enforce the university's business rules and automate important Registrar's Office operations.

The module also incorporates an activity logging mechanism that records database operations, including successful enrollments, rejected enrollment requests, score changes and GPA updates.

## 2. Project Objectives

The main objectives of this project are:

- To develop reusable stored functions and procedures using PL/SQL.
- To enforce the university's student enrollment requirements.
- To prevent duplicate enrollments and course capacity violations.
- To validate student scores and calculate corresponding letter grades.
- To automatically calculate and update student GPAs.
- To maintain an activity log of important database operations.
- To use cursors for batch processing and generating course reports.
- To integrate and test all developed functions and procedures through a simulated Registration Day.

## 3. Project Structure

The project is organized into five phases, each implemented in a separate SQL script.

### Phase 0: Setup and SQL Baseline

**File:** `01_setup_and_baseline.sql`

This phase establishes the foundation of the Registrar Module.

It involves creating the `REGISTRAR_LOG` table and its corresponding sequence to record important database activities.

It also includes three SQL queries that provide an initial overview of course capacity, student GPA differences and enrollments awaiting grades.

### Phase 1: Helper Functions

**File:** `02_functions.sql`

This phase introduces five reusable functions responsible for retrieving information and performing calculations.

| Function | Purpose |
|---|---|
| `fn_letter_grade` | Converts numerical scores into letter grades. |
| `fn_student_name` | Retrieves a student's full name. |
| `fn_seats_left` | Calculates the remaining seats in a course. |
| `fn_student_average` | Calculates the average of a student's graded scores. |
| `fn_can_enroll` | Determines whether a student satisfies the enrollment requirements. |

These functions provide reusable logic for the procedures developed in the following phase.

### Phase 2: Core Procedures

**File:** `03_procedures.sql`

This phase implements the procedures responsible for performing the main Registrar Module operations.

| Procedure | Purpose |
|---|---|
| `pr_log_action` | Records database activities in the logging table. |
| `pr_round_score` | Rounds scores to the nearest 0.5. |
| `pr_enroll_student` | Processes student enrollment requests. |
| `pr_record_score` | Validates and records student scores and letter grades. |
| `pr_recalculate_gpa` | Recalculates and updates a student's GPA. |

The procedures reuse the helper functions developed in Phase 1 to avoid unnecessary repetition of code.

### Phase 3: Batch Processing and Reports

**File:** `04_batch_and_reports.sql`

This phase introduces cursor-based processing and reporting.

It contains two procedures:

- `pr_recalculate_all_gpas`: Processes active students and recalculates their GPAs according to the specified minimum number of graded courses.
- `pr_course_report`: Generates course reports containing instructor information, available seats, graded enrollment counts, average scores and letter grade distributions.

### Phase 4: Registration Day Integration Test

**File:** `05_registration_day_test.sql`

This phase integrates the functions and procedures developed throughout the project.

A simulated Registration Day is conducted to test enrollment requests, score recording, GPA recalculation, activity logging and course reporting.

The test concludes with a `ROLLBACK` statement to restore the original database state and allow the test to be executed repeatedly.

## 4. Business Rules Implemented

The Registrar Module is designed to enforce the following business rules:

| Rule | Description |
|---|---|
| R1 | Only active students may enroll in courses. |
| R2 | Students cannot enroll twice in the same course. |
| R3 | Active enrollments cannot exceed course capacity. |
| R4 | Students enrolling in 500-level courses must have a GPA of at least 3.0. |
| R5 | Scores must be between 0 and 100 and rounded to the nearest 0.5. |
| R6 | Letter grades are assigned according to the specified score ranges. |
| R7 | GPA is calculated using the average of graded scores divided by 25, rounded to two decimal places and capped at 4.00. |
| R8 | Important database operations are recorded in `REGISTRAR_LOG`. |
| R9 | Transaction control is handled by the calling program rather than individual functions and procedures. |

## 5. Design Decisions

The following design considerations guide the development of the Registrar Module.

### 5.1 Use of VARCHAR2 in fn_can_enroll

The `fn_can_enroll` function returns a `VARCHAR2` value instead of a BOOLEAN value because it is intended to be called from SQL statements.

This also allows the function to return specific messages describing why an enrollment request was rejected.

### 5.2 Reusability of Functions

Helper functions are developed to centralize calculations and validation logic. Other procedures reuse these functions instead of duplicating their operations.

### 5.3 Centralized Logging

The `pr_log_action` procedure provides a common mechanism for recording important database activities. Other procedures use it to maintain consistent activity records.

### 5.4 Transaction Management

Functions and procedures do not contain `COMMIT` or `ROLLBACK` statements. Transaction management is controlled by the calling program to ensure that operations can be saved or undone when necessary.

## 6. Testing and Verification

The project is tested at two levels: individual function and procedure testing, followed by an integration test.

Individual tests verify that each database object performs its intended operation.

The Registration Day integration test verifies the interaction between the different database objects under realistic registration conditions.

The verification process includes:

- Testing successful and rejected enrollment requests.
- Checking course capacity restrictions.
- Validating score ranges and score rounding.
- Verifying letter grade assignments.
- Recalculating student GPAs.
- Checking activity records in `REGISTRAR_LOG`.
- Generating course reports.
- Confirming that the rollback restores the original database state.
- Checking that all developed functions and procedures are VALID.

**Testing Results:** To be completed after executing the project scripts and recording the actual outputs.

## 7. Lessons Learned

This project provides an opportunity to understand how PL/SQL can be used to develop database applications that automate business processes.

The main learning areas include:

- Understanding the differences between stored functions and procedures.
- Working with IN, OUT and IN OUT parameter modes.
- Using default parameter values and named notation.
- Implementing conditional statements and loops.
- Working with explicit and parameterized cursors.
- Combining SQL statements with PL/SQL programming.
- Implementing database validation and activity logging.
- Understanding transaction management and data consistency.

This section will be expanded to reflect the concepts and practical skills gained during implementation.

## 8. Challenges Encountered

During the development of the project, challenges may arise when implementing and connecting the different database objects.

The following section will document the actual difficulties encountered, their causes and the solutions applied.

Examples of areas to document include:

- Understanding and implementing PL/SQL parameter modes.
- Handling invalid records and database exceptions.
- Working with nested cursors.
- Reusing functions within procedures.
- Debugging compilation and execution errors.
- Testing database transactions without permanently changing existing records.

The final descriptions will be based on the actual development and testing experience.

## 9. Conclusion

The AUCA Registrar Module demonstrates the application of Oracle PL/SQL in automating university registration and academic record management.

Through the implementation of stored functions, procedures, cursors and transaction management, the project provides a structured approach to enforcing business rules, processing student enrollments, managing academic scores and recalculating GPAs.

The project also highlights the importance of reusable programming logic, data validation, activity logging and database integrity in developing reliable database applications.
