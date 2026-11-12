# INSY 8311 – Database Development with PL/SQL

**Name:** Muyango Hirwa Herve
**ID:** 29276
**Branch:** 29276_muyango_hirwa_herve_assignment4
**Course:** INSY 8311 – Database Development with PL/SQL


## Assignment 4: The AUCA Registrar Module - Procedures and Functions


## 1. Project Overview
This project implements a Registrar Module for AUCA using PL/SQL. It manages student course enrollment, score recording, GPA recalculation, and course reporting. The module applies the required business rules and records important activities in `REGISTRAR_LOG`.

## 2. Project Structure
All assignment files are stored in `Assignment4/`.

```text
Assignment4/
├── 01_setup_and_baseline.sql
├── 02_functions.sql
├── 03_procedures.sql
├── 04_batch_and_reports.sql
├── 05_registration_day_test.sql
├── README.md
└── 29276_muyango_hirwa_herve_assignment4.pdf
```

- **01_setup_and_baseline.sql:** Creates the registrar log table and sequence and runs baseline queries.
- **02_functions.sql:** Contains five helper functions for grades, student information, course capacity, averages, and enrollment validation.
- **03_procedures.sql:** Contains procedures for logging, score rounding, enrollment, score recording, and GPA recalculation.
- **04_batch_and_reports.sql:** Contains batch GPA recalculation and course reporting procedures and their demonstrations.
- **05_registration_day_test.sql:** Runs the Registration Day integration test and verifies rollback.
- **README.md:** Documents the project, implementation, design decisions, testing, and lessons learned.
- **PDF report:** Contains source code, test evidence, and Phase 4 results.

## 3. How to Run the Project
Open Oracle SQL Developer and execute the scripts in this order:

1. `01_setup_and_baseline.sql`
2. `02_functions.sql`
3. `03_procedures.sql`
4. `04_batch_and_reports.sql`
5. `05_registration_day_test.sql`

Enable DBMS Output for blocks that display messages:

```sql
SET SERVEROUTPUT ON;
```

Run each phase after the previous one completes successfully. The integration test uses `ROLLBACK` to restore the database after testing.

## 4. Business Rules Implemented
- **R1:** Only active students can enroll.
- **R2:** A student cannot enroll in the same course twice.
- **R3:** Course capacity cannot be exceeded.
- **R4:** 500-level courses require a minimum GPA of 3.0.
- **R5:** Scores must be between 0 and 100 and rounded to the nearest 0.5.
- **R6:** Letter grades follow the required score ranges.
- **R7:** GPA is calculated from graded scores divided by 25, rounded to two decimal places, and capped at 4.00.
- **R8:** Enrollment, rejection, score, and GPA activities are recorded in `REGISTRAR_LOG`.
- **R9:** Stored functions and procedures do not issue `COMMIT` or `ROLLBACK`.

## 5. Implementation Summary

### Phase 0 – Setup and Baseline
Created `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`. Three baseline queries check course capacity, compare stored and calculated GPAs, and identify students waiting for grades.

The initial database contained 75 enrollments and zero registrar log records. The GPA check identified student Xander Morris with a stored GPA of 3.00 and a calculated GPA of 3.62.

### Phase 1 – Helper Functions
Implemented five functions:
- `fn_letter_grade`
- `fn_student_name`
- `fn_seats_left`
- `fn_student_average`
- `fn_can_enroll`

These functions provide reusable calculations and validation logic.

**Design decision – `VARCHAR2` instead of `BOOLEAN`:**  
`fn_can_enroll` returns `VARCHAR2` because its result is used in SQL statements and procedures. A traditional PL/SQL `BOOLEAN` value cannot be directly selected as a normal SQL column value. Text results such as `OK`, `COURSE FULL`, and `STUDENT NOT ACTIVE` are easy to use and understand.

### Phase 2 – Core Procedures
Implemented five procedures:
- `pr_log_action`
- `pr_round_score`
- `pr_enroll_student`
- `pr_record_score`
- `pr_recalculate_gpa`

They handle logging, score rounding, enrollment validation, score updates, and GPA recalculation. They reuse helper functions to avoid repeating logic.

### Phase 3 – Batch Processing and Reports
Implemented:
- `pr_recalculate_all_gpas`: Uses a cursor to recalculate GPAs for eligible active students and counts changed and unchanged records.
- `pr_course_report`: Uses explicit and parameterized cursors to report course information, enrollment statistics, average scores, and grade distributions.

The demonstrations produced these results:
- Default GPA recalculation: 50 changed, 0 unchanged.
- Minimum of three graded courses: 0 changed, 6 unchanged.
- English report: 1 course, 3 enrollments, average score 93, and 3 A grades.
- All-departments report: 15 courses and 75 enrollments.

### Phase 4 – Registration Day Integration Test
The integration test checked enrollment approvals and rejections, score recording, GPA updates, course reporting, logging, object validity, and rollback.

All 12 required functions and procedures were verified as `VALID`.

The test results included:
- One successful enrollment and six rejected enrollment requests.
- Score 87.3 rounded to 87.5 (B).
- Score 91.2 rounded to 91 (A).
- Score 105 rejected as outside the allowed range.
- Enrollment 9999 rejected because it does not exist.
- Student 1001 GPA changed from 3.80 to 3.57.
- Student 1010 GPA changed from 2.80 to 3.05.

After `ROLLBACK`, the database returned to 75 enrollments, zero test log records, student 1049 was Active again, and course 115 capacity was restored to 35.

## 6. Challenges Faced
During this assignment, I faced challenges understanding `IN`, `OUT`, and `IN OUT` parameters, working with cursors, and applying enrollment validation in the correct order. I also had to ensure that rejected operations did not incorrectly change the database. I addressed these problems by testing each function and procedure separately before running the complete integration test.

## 7. Lessons Learned
Through this assignment, I improved my understanding of PL/SQL functions, procedures, parameters, and cursors. I learned how to reuse database logic, validate records, calculate GPAs, and keep activity logs. I also understood the importance of testing different situations and using `ROLLBACK` to restore data after testing.

## 8. Testing 

The project was tested in Oracle SQL Developer. Each function and procedure was tested individually before running the complete integration test. I checked successful and rejected enrollments, score validation and rounding, GPA recalculation, course reports, and activity logging.

The final test confirmed that all 12 functions and procedures were valid and that the system followed the required business rules. I also used `ROLLBACK` to restore the database to its original state, confirming that the enrollment count remained 75 and the registrar log returned to zero records.

Screenshots of the main test results are included in the PDF report.

---
**End of README**
