# AUCA INSY 8311 – Assignment 4: Registrar Module

**Student Name:** Dushimimana Rukundo Bless  
**Student ID:** 20251SEN476  
**Course:** INSY 8311 – Database Development with PL/SQL  
**University:** Adventist University of Central Africa (AUCA)

---

## 1. Project Overview

The Registrar Module is a database project developed using Oracle PL/SQL to support student registration and academic record management at AUCA.

The project implements stored functions and procedures to manage course enrollment, validate student scores, calculate GPAs, generate reports, and record database activities.

The main objective is to enforce the university's business rules and reduce errors during registration and academic record management.

## 2. Project Structure

The project is organized into five phases:

```text
Assignment4/
│
├── 01_setup_and_baseline.sql
├── 02_functions.sql
├── 03_procedures.sql
├── 04_batch_and_reports.sql
├── 05_registration_day_test.sql
├── README.md
└── 20251SEN476_dushimimana_rukundo_bless_assignment4.pdf
```

## 3. Technologies Used

- Oracle Database 21c Express Edition
- SQL and PL/SQL
- SQL*Plus
- Visual Studio Code
- Git and GitHub

## 4. Implementation Overview

### Phase 0: Setup and SQL Baseline

Created the `REGISTRAR_LOG` table and `REGISTRAR_LOG_SEQ` sequence to record activities performed by the Registrar Module.

Also performed baseline SQL queries to examine course capacity, student GPAs, and enrollments waiting for grades.

### Phase 1: Helper Functions

Developed five helper functions:

- `FN_LETTER_GRADE`
- `FN_STUDENT_NAME`
- `FN_SEATS_LEFT`
- `FN_STUDENT_AVERAGE`
- `FN_CAN_ENROLL`

These functions provide reusable logic for grade calculation, student information retrieval, course capacity checking, average calculation, and enrollment validation.

### Phase 2: Core Procedures

Developed procedures to manage the main registrar operations:

- `PR_LOG_ACTION`
- `PR_ROUND_SCORE`
- `PR_ENROLL_STUDENT`
- `PR_RECORD_SCORE`
- `PR_RECALCULATE_GPA`

These procedures handle logging, score rounding, enrollment processing, score recording, and GPA updates.

### Phase 3: Batch Processing and Reports

Implemented two procedures:

- `PR_RECALCULATE_ALL_GPAs`: Recalculates GPAs for eligible active students and counts changed and unchanged GPAs.
- `PR_COURSE_REPORT`: Generates course reports containing enrollment statistics, available seats, average scores, and grade distributions.

Cursor FOR loops, explicit cursors, and parameterized cursors were used in this phase.

### Phase 4: Registration Day Integration Test

Created an integration test script to simulate registration activities.

The test covers enrollment requests, score recording, GPA recalculation, course reporting, and registrar log verification.

The script ends with `ROLLBACK` to restore the database to its original state after testing.

## 5. Design Decisions

Complete these explanations based on the decisions you actually made:

- **VARCHAR2 instead of BOOLEAN:** Explain why `FN_CAN_ENROLL` returns text messages instead of a Boolean value.
- **Reusable functions and procedures:** Explain how previously created objects were reused to avoid repeating logic.
- **Cursor usage:** Explain why cursors were used to process multiple students, courses, and enrollments.
- **Transaction management:** Explain why `COMMIT` and `ROLLBACK` were handled by the calling program rather than inside the procedures.

## 6. Testing and Verification

Testing was performed throughout the five phases.

The verification process included:

- Checking whether database objects compiled successfully.
- Testing functions using SQL SELECT statements.
- Testing procedures with different parameter values.
- Checking enrollment and score validation.
- Verifying GPA calculations and course reports.
- Checking registrar log records.
- Confirming that rollback restored the original database records.

**Actual testing observations:** Add your own results, including any differences from the expected results.

## 7. Challenges Faced

Describe the actual challenges encountered during implementation.

Consider whether you experienced:

- PL/SQL compilation errors.
- Invalid object dependencies between procedures.
- Incorrect table or column references.
- Cursor handling problems.
- Git branching, committing, or pushing issues.

Explain how you resolved the challenges you actually experienced.

## 8. Lessons Learned

Describe what you learned while completing this project.

Consider the following topics:

- Creating and managing stored functions and procedures.
- Using IN, OUT, and IN OUT parameters.
- Working with explicit and parameterized cursors.
- Handling database transactions.
- Reusing PL/SQL objects.
- Enforcing business rules through database programming.

---

**End of Assignment 4 – Registrar Module**