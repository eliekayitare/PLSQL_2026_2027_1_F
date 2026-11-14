REGISTRAR MODULE

Assignment 4 — Database Development with PL/SQL

| Student | Umulisa Rugira Cynthia |
| --- | --- |
| Student ID | 29581 |
| Database | Oracle Database — XEPDB1 |


Project documentation

## 1. Introduction

This assignment develops a PL/SQL-based Registrar Module for managing student course enrolment, score recording, GPA recalculation, course reporting, and registrar activity logging. The module uses reusable functions and procedures so that registrar operations follow the business rules defined for the assignment.

The database objects are created in the LECTURER schema. Registrar staff use the procedures to perform operations instead of directly writing INSERT or UPDATE statements against the enrolment and student records. The procedures call shared functions where appropriate, which keeps rule checking and calculations in reusable units.

## 2. Objectives

- Create a registrar log table to record successful and rejected operations.
- Create functions for student names, letter grades, available course seats, student averages, and enrolment eligibility.
- Create procedures to log actions, round scores, enrol students, record scores, and recalculate  GPA.
- Create batch GPA recalculation and course reporting procedures.
- Test the complete registration-day workflow and demonstrate transaction rollback.
## 3. Files and execution order

The module is divided into five SQL scripts. Run them in numerical order because later scripts use database objects created by earlier scripts.

| Script | Phase | Main contents |
| --- | --- | --- |
| 01_setup_and_baseline.sql | Phase 0 | Creates REGISTRAR_LOG and runs three baseline queries: course capacity, GPA differences, and students waiting for grades. |
| 02_functions.sql | Phase 1 | Creates fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, and fn_can_enroll; includes a SELECT test. |
| 03_procedures.sql | Phase 2 | Creates pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, and pr_recalculate_gpa; includes procedure tests. |
| 04_batch_and_reports.sql | Phase 3 | Creates pr_recalculate_all_gpas and pr_course_report; includes batch and reporting tests. |
| 05_registration_day_test.sql | Phase 4 | Runs an integration test covering enrolment requests, score recording, GPA recalculation, course reporting, and log checks. |

## 4. How to run the scripts

1. Connect to the Oracle database using the LECTURER schema and the XEPDB1 pluggable database.
1. Open each SQL file in Oracle SQL Developer.
1. Run each file as a script using F5, not only as a single statement. The scripts contain SQL*Plus commands such as SET SERVEROUTPUT ON and script-level test blocks.
1. Run the files in this order: 01, 02, 03, 04, and 05.
1. Review the Script Output / DBMS Output and query results after each phase.
The scripts are also suitable for SQL*Plus using the @ command, for example:

```sql
@01_setup_and_baseline.sql
```

```sql
@02_functions.sql
```

```sql
@03_procedures.sql
```

```sql
@04_batch_and_reports.sql
```

```sql
@05_registration_day_test.sql
```

## 5. Database objects

### 5.1 Registrar log

Script 01 creates REGISTRAR_LOG and the later procedures insert records into it. The table stores a log ID, action, student ID, course ID, details, user, and timestamp. The allowed action values are ENROLL, ENROLL_REJECTED, SCORE, SCORE_REJECTED, and GPA_UPDATE. The setup script drops and recreates the log table and sequence so the setup can be run again.

### 5.2 Functions

- fn_letter_grade(p_score) — Returns A, B, C, D, or F based on the score; returns NULL when the score is NULL. Implements R6.
- fn_student_name(p_student_id) — Returns the student's first and last name, or 'Unknown student' when the ID does not exist.
- fn_seats_left(p_course_id) — Returns maximum course capacity minus active enrolments; returns NULL when the course does not exist. Implements R3.
- fn_student_average(p_student_id) — Returns the rounded average of the student's non-NULL scores, or NULL when no scores are graded. Supports R7.
- fn_can_enroll(p_student_id, p_course_id) — Checks enrolment conditions and returns 'OK' or the first rejection reason. Implements the checks for R1–R4 and uses fn_seats_left for R3.

### 5.3 Procedures

- pr_log_action — Inserts an action into REGISTRAR_LOG. Course ID and details have default NULL values.
- pr_round_score — Uses an IN OUT parameter to round a score to the nearest 0.5. For example, 87.3 becomes 87.5.
- pr_enroll_student — Calls fn_can_enroll. If the result is OK, it inserts an active enrolment and logs ENROLL; otherwise it logs ENROLL_REJECTED and returns the rejection reason.
- pr_record_score — Checks that a score is between 0 and 100, rounds it, calculates its letter grade, updates the enrolment, and logs either SCORE or SCORE_REJECTED.
- pr_recalculate_gpa — Calculates a student's GPA from graded scores using average score divided by 25, rounded to two decimal places and capped at 4.00. It returns old and new GPA through OUT parameters.
- pr_recalculate_all_gpas — Processes active students who meet the minimum number of graded courses and returns counts of changed and unchanged GPA values.
- pr_course_report — Prints course information, available seats, graded enrolment count, average score, grade counts, and department totals. It uses an explicit outer cursor and a parameterized inner cursor.

## 6. Enrolment decision logic

The fn_can_enroll function returns VARCHAR2 rather than a PL/SQL BOOLEAN. This allows its result to be displayed in SQL queries and used by other database objects. It returns the first failed condition in the following order:

1. STUDENT NOT FOUND
1. STUDENT NOT ACTIVE
1. COURSE NOT FOUND
1. ALREADY ENROLLED
1. COURSE FULL
1. GPA TOO LOW
1. OK — all checks passed.
The order matters because the function stops at the first failed condition. For example, a student whose status is not Active is rejected at that check before the function proceeds to the course and capacity checks.

## 7. Rule implementation overview

| Rule | Requirement | Implementation in the scripts |
| --- | --- | --- |
| R1 | Student must be active | fn_can_enroll; batch recalculation processes Active students. |
| R2 | Prevent duplicate enrolment | fn_can_enroll checks for an existing student-course row; pr_enroll_student also handles DUP_VAL_ON_INDEX only if raised by the insert. |
| R3 | Course capacity | fn_seats_left is used by fn_can_enroll and pr_course_report. |
| R4 | GPA requirement for 500-level courses | fn_can_enroll checks the course code and requires GPA of at least 3.0 for a 500-level course. |
| R5 | Score validation and rounding | pr_record_score checks the 0–100 range; pr_round_score rounds valid scores to the nearest 0.5. |
| R6 | Letter grade conversion | fn_letter_grade converts a score into a letter grade; pr_record_score uses it when saving a score. |
| R7 | GPA calculation | fn_student_average supplies the average; pr_recalculate_gpa divides by 25, rounds to two decimals, and caps GPA at 4.00. |
| R8 | Audit logging | pr_log_action is called by the enrolment, score, and GPA procedures. |
| R9 | Transaction control | The procedures do not issue COMMIT or ROLLBACK; the calling test or user controls the transaction. |

## 8. Testing and transaction handling

Each phase contains tests for the objects created in that phase. Phase 2 tests logging, score rounding, enrolment, score recording, and GPA recalculation. Phase 3 tests batch GPA processing with the default minimum of one graded course and with a minimum of three, then calls the course report for Computer Science, English, and all departments.

Phase 4 is an integration test. It prepares test data, sends several enrolment requests, records scores for selected enrolments, recalculates GPA for students 1001 and 1010, and generates the Computer Science report. It then checks the registrar log, checks the status of the created functions and procedures, and runs ROLLBACK to undo the test's uncommitted data changes.

ROLLBACK is used by the test scripts to make tests repeatable. The stored data changes are undone, but Oracle sequence values are not rolled back, so sequence-generated IDs may continue increasing when a test is run again.

## 9. Results and observations

The baseline GPA query in Phase 0 identifies students whose stored GPA differs from the GPA calculated from graded scores by more than 0.5. The batch procedure in Phase 3 uses a different measurement: it counts every eligible active student whose GPA changes, even when the difference is smaller than 0.5.

The test results previously recorded for the unchanged starter data were: the Phase 0 query identified student 1050, Xander Morris, with stored GPA 3.00 and calculated GPA 3.62. The Phase 3 batch test reported 50 changed and 0 unchanged for the default minimum of one graded course, and 6 changed and 0 unchanged for a minimum of three graded courses. These figures are execution results supplied during the project discussion; they should be checked against the latest run if the starter data has changed.

The Phase 0 query only displays differences greater than 0.5, while the Phase 3 procedure counts any GPA difference. Therefore, the two outputs are not expected to show the same number of students.

## 10. Design decisions

- VARCHAR2 return value for fn_can_enroll: it returns 'OK' or a readable rejection reason, which can be selected in SQL and displayed in reports.
- Reusable functions: fn_seats_left, fn_student_average, fn_letter_grade, and fn_student_name avoid repeating the same calculations or lookups in multiple procedures.
- IN OUT and OUT parameters: pr_round_score changes the caller's score variable; pr_recalculate_gpa returns both the old and new GPA values.
- Caller-controlled transactions: procedures do not commit or roll back, so the caller can decide whether to save or undo a group of operations.
- Aggregate lookup in pr_record_score: MAX is used to retrieve the previous score and related IDs in one query. The subsequent UPDATE row count is used to detect a missing enrollment.

## 11. Challenges faced

- Keeping the order of enrolment checks correct: fn_can_enroll must return the first failed rule, so the sequence of checks affects the rejection message.
- Handling missing enrolment IDs while retaining old-score information: the procedure uses an aggregate query before the UPDATE and checks SQL%ROWCOUNT afterward.
- Making tests independent: batch GPA recalculation changes multiple rows, so ROLLBACK is needed between test calls when they must start from the same original data.
- Understanding transaction control: leaving COMMIT and ROLLBACK to the caller makes it possible to run the integration test without permanently changing the starter records.
- Managing cursor-based reporting: pr_course_report uses an explicit outer cursor and a parameterized inner cursor to report enrolments for each course.

## 12. What I learned

- How to create and use PL/SQL functions and procedures to separate business rules into reusable database objects.
- How IN, OUT, and IN OUT parameters pass information between procedures and their callers.
- How default parameter values and named notation make procedure calls more flexible.
- How cursors can be used to process course and enrolment records and generate grouped reports.
- How to validate data, calculate letter grades and GPA, and log both successful and rejected operations.
- Why transaction control should be planned so that test data can be rolled back without saving unwanted changes.

## 13. Conclusion

The Registrar Module brings enrolment validation, score recording, GPA calculation, course reporting, and audit logging together through PL/SQL functions and procedures. Dividing the work into five ordered scripts makes the module easier to create and test. The integration test demonstrates how the objects work together while preserving the original test data through transaction rollback.


