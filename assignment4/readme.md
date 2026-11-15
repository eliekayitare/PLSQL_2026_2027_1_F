# Assignment 4: PL/SQL Registrar Module

**Name:** Uwera Justine | **ID:** 28866

An Oracle PL/SQL module that handles student enrollment, score recording, GPA calculation and course reporting. Every action is written to an audit table (`REGISTRAR_LOG`), and all tests finish with `ROLLBACK` so the existing data is left unchanged.

## Prerequisites

- Oracle Database with SQL*Plus, SQL Developer or similar.
- Existing tables:
  - `STUDENTS` (`student_id`, `first_name`, `last_name`, `gpa`, `status`)
  - `COURSES` (`course_id`, `course_code`, `course_name`, `instructor`, `department`, `max_students`)
  - `ENROLLMENTS` (`enrollment_id`, `student_id`, `course_id`, `enrollment_date`, `grade`, `score`, `status`)
- An existing sequence `enrollment_seq` (used by `pr_enroll_student`; it is not created in these scripts).
- `SET SERVEROUTPUT ON` to see test output.

## How to Run

Run the scripts in order:

1. `01_setup_and_baseline.sql`
2. `02_functions.sql`
3. `03_procedures.sql`
4. `04_batch_and_reports.sql`
5. `05_registration_day_test.sql`

Script 01 runs `CREATE TABLE` and `CREATE SEQUENCE`, so run it only once; running it again fails because the objects already exist.

## Business Rules

| Rule | Description |
| --- | --- |
| R1 | Only students with status `Active` can enroll |
| R2 | No duplicate enrollment in the same course |
| R3 | Course capacity (`max_students`) cannot be exceeded; only `Active` enrollments count |
| R4 | 500-level courses (course code starting with `5`) require GPA of at least 3.0 |
| R5 | Scores must be 0 to 100 and are rounded to the nearest 0.5 |
| R6 | Letter grade: A 90+, B 80+, C 70+, D 60+, otherwise F |
| R7 | GPA = average score / 25, capped at 4.00 |
| R8 | Enrollments, scores and GPA changes are logged in `REGISTRAR_LOG` |

| R9 | Coding standards: header comments, `%TYPE` parameters, exception handling, default and named parameters |

## Objects

### Table and sequence

- `registrar_log` with actions `ENROLL`, `ENROLL_REJECTED`, `SCORE`, `SCORE_REJECTED`, `GPA_UPDATE`
- `registrar_log_seq`

### Functions

| Name | Returns |
|---|---|
| `fn_letter_grade(p_score)` | Letter grade A to F, or `NULL` |
| `fn_student_name(p_student_id)` | Full name, or `Unknown student` |
| `fn_seats_left(p_course_id)` | Remaining seats, or `NULL` if the course is not found |
| `fn_student_average(p_student_id)` | Average of graded scores (2 decimals) |
| `fn_can_enroll(p_student_id, p_course_id)` | `OK`, or the first failed rule: `STUDENT NOT FOUND`, `STUDENT NOT ACTIVE`, `COURSE NOT FOUND`, `ALREADY ENROLLED`, `COURSE FULL`, `GPA TOO LOW` |

### Procedures

| Name | Description |
|---|---|
| `pr_log_action` | Inserts a row into `REGISTRAR_LOG` |
| `pr_round_score` | Rounds a score to the nearest 0.5 (`IN OUT`) |
| `pr_enroll_student` | Validates with `fn_can_enroll`, inserts the enrollment, logs the result |
| `pr_record_score` | Validates, rounds and grades a score, updates the enrollment, logs old and new score |
| `pr_recalculate_gpa` | Recalculates one student's GPA and logs the change |
| `pr_recalculate_all_gpas` | Recalculates GPAs for all `Active` students with at least `p_min_graded` graded courses (default 1); returns changed and unchanged counts |
| `pr_course_report` | Prints per-course seats, graded count, average and grade distribution, plus totals; optional `p_department` filter (default: all) |

## Testing

- Scripts 02, 03 and 04 each include their own tests.
- `05_registration_day_test.sql` runs the full scenario: a suspended student, a full course, a non-existent student and course, valid and invalid scores, GPA recalculation, the Computer Science report, log counts and an object-validity check. It ends with `ROLLBACK`.

