# AUCA Registrar Module – INSY 8311 Assignment 4

Name:Musabwa Kagisha Jemuel  
Student ID:20251SEN172 

## 1.This folder contains 7 documents:
-01_setup_and_baseline_.sql:It prepares the database and creates the structures needed by the system.
-02_functions.sql:This is for creating functions that performs specific tasks and returns results.
-03_procedures.sql:It creates instructions that perform specific tasks in the registrar system.
-04_batch_and_reports.sql:It processes many records at once and produces reports about the registration system.
-05_registration_day_test.sql:It tests the registrar system using sample registration activities to confirm that everything works correctly.
-.pdf document:Which serves as the report for the work.
-README.md:Which guides the user on how to run the codes from 01 to 05 .sql.

#Requirements to run these Queries:
-Oracle database
-Oracle sql developer connected to your database

#How to run These queries:
In your sql developer:
-Select the querry you want to execute then
-ctrl + enter to run the querry
-Before running the next querry make sure that you delete the output of the previous querry to avoid confusion

## 2. How the module is organised

| Script | Phase | Content |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `REGISTRAR_LOG` + `REGISTRAR_LOG_SEQ`, three baseline queries |
| `02_functions.sql` | 1 | `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll` + SELECT proofs |
| `03_procedures.sql` | 2 | `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa` |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas`, `pr_course_report` + test calls |
| `05_registration_day_test.sql` | 4 | Single-transaction integration test, ends with `ROLLBACK` |

Run them in numeric order as the `lecturer` user in `XEPDB1`.

Dependency layers (lower layers never call higher ones):
fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average
        -> fn_can_enroll (uses fn_seats_left)
pr_log_action, pr_round_score
        -> pr_enroll_student (fn_can_enroll, fn_student_name, pr_log_action)
        -> pr_record_score   (pr_round_score, fn_letter_grade, pr_log_action)
        -> pr_recalculate_gpa (fn_student_average, pr_log_action)
        -> pr_recalculate_all_gpas (pr_recalculate_gpa)
fn_seats_left, fn_letter_grade -> pr_course_report
## 3. Design decisions

 **No COMMIT/ROLLBACK in the module (R9).** The caller decides; the Registration Day script and the Phase 3 tests end with `ROLLBACK`, so they can be re-run with identical results and do not disturb each other.
**Functions never change data**, so they can be used inside SELECT statements.
**Logging is centralised in `pr_log_action`** (R8): one place sets `USER`/`SYSDATE` and uses the sequence.
**Parameters and variables use `%TYPE`** wherever they hold a column value; rule constants (3.0, 4.00, 25, 0/100) are named constants, not scattered literals.
**`pr_record_score`** reads the student/course of the enrollment first so rejected scores can still be logged with context, then uses `SQL%ROWCOUNT` to detect a missing enrollment.
**`pr_enroll_student`** also handles `DUP_VAL_ON_INDEX` so a duplicate that slips past `fn_can_enroll` is reported as `ALREADY ENROLLED`.
**Schema fit:** `courses` stores `instructor` and `department` as plain text, so `pr_course_report` filters on `courses.department` and prints `courses.instructor`; no join to `EMPLOYEES`/`DEPARTMENTS` is needed.
**R2** counts any existing enrollment row of that student in that course (the table also has `UNIQUE(student_id, course_id)`, and `pr_enroll_student` handles `DUP_VAL_ON_INDEX` as a safety net).

### Why `fn_can_enroll` returns VARCHAR2 instead of BOOLEAN

1. A BOOLEAN can only say yes/no; the Registrar needs to know **which** rule failed, and `pr_enroll_student` stores that reason in the log and message.
2. BOOLEAN is a PL/SQL type. In Oracle versions before 23ai, a SQL statement cannot receive a BOOLEAN, so `SELECT fn_boolean_function(...) FROM dual` fails (typically ORA-06552 / PLS-00382 / ORA-00902 invalid datatype). VARCHAR2 works in PL/SQL and in SQL.

## 4. Phase 0 baseline (snapshot of the sample data)

**Capacity overview** (highest fill rate first)

| Code | Name | Max | Active | Seats left | Fill % |
|---|---|---|---|---|---|
| CS202 | PL/SQL Programming | 25 | 10 | 15 | 40.0 |
| CS201 | Database Management Systems | 30 | 9 | 21 | 30.0 |
| CS101 | Introduction to Programming | 35 | 10 | 25 | 28.6 |
| CS301 | Data Structures | 30 | 6 | 24 | 20.0 |
| CS302 | Web Development | 35 | 6 | 29 | 17.1 |
| CS401 | Algorithms | 25 | 4 | 21 | 16.0 |
| CS403 | Computer Networks | 28 | 4 | 24 | 14.3 |
| CS402 | Software Engineering | 30 | 4 | 26 | 13.3 |
| MATH201 | Linear Algebra | 35 | 4 | 31 | 11.4 |
| CS404 | Operating Systems | 30 | 3 | 27 | 10.0 |
| CS501 | Machine Learning | 20 | 2 | 18 | 10.0 |
| MATH101 | Calculus I | 40 | 4 | 36 | 10.0 |
| ENG101 | English Composition | 35 | 3 | 32 | 8.6 |
| BUS101 | Business Communication | 40 | 3 | 37 | 7.5 |
| PSY101 | Introduction to Psychology | 45 | 3 | 42 | 6.7 |

**GPA check** (stored GPA differs by more than 0.5 from the R7 GPA): only one student — 1050 Xander Morris, stored 3.0, R7 3.62.

**Waiting for grades:** 1001 Alice Johnson, 1003 Carol White, 1007 Grace Wilson, 1009 Ivy Taylor (1 ungraded course each).

## 5. Phase 3 – batch GPA recalculation

| Call | changed | unchanged |
|---|---|---|
| default (`p_min_graded` = 1) | 50 | 0 |
| named (`p_min_graded => 3`) | 6 | 0 |

All 50 students are Active and have at least one graded course, so the default call touches everyone, and every stored GPA differs from its R7 value (the sample data stores one-decimal GPAs such as 3.8, while R7 gives two decimals), so all 50 are updated. With `p_min_graded => 3` only the 6 students with three or more graded courses are processed. The Phase 0 GPA check lists just one student because it only shows differences above 0.5; the batch also corrects the small differences, which is why its count is much larger. Both calls are rolled back, so the stored data is unchanged for Phase 4.

## 6. Lessons learned
- Putting every rule in one place (`fn_can_enroll`, `fn_seats_left`, `pr_log_action`) meant each rule was written once and reused; changing a rule later touches one object.
- The calling program owning COMMIT/ROLLBACK (R9) makes the module easy to test: the Registration Day script can do real inserts and updates and then undo them, so it gives the same results on every run.
- Functions that only read data can be used in plain SELECT statements, and a VARCHAR2 result carries a reason, which a BOOLEAN cannot.
- OUT and IN OUT parameters, default values and named notation are not just syntax: a DEFAULT parameter placed before OUT parameters forces named notation for the rest of the call.
- Reading the real table definitions before coding matters: the order of checks, NULL handling and rounding (87.3 to 87.5, GPA to 2 decimals, capped at 4.00) all depend on the actual data.

## 7. Challenges faced
- **Enforcing the rules in the right order:** `fn_can_enroll` has to return the first failing rule in a fixed order (student exists, Active, course exists, not already enrolled, seats, GPA), and each lookup must handle `NO_DATA_FOUND` without raising an error.
- **Matching the schema:** `courses` stores `instructor` and `department` as plain text and has a `UNIQUE(student_id, course_id)` constraint on enrollments, so the department report filters on `courses.department` and the enrollment procedure also handles `DUP_VAL_ON_INDEX`.
- **Logging rejected scores for missing enrollments:** there is no student or course to record, so the context is looked up first and stays NULL, and `SQL%ROWCOUNT` detects the missing row.
- **Re-runnable tests:** the Registration Day script changes real data (suspending student 1049, shrinking course 115), so everything runs in one transaction that ends in `ROLLBACK`; the Phase 3 calls are also rolled back so Phase 4 starts from GPA 3.80 for student 1001.
- **Rounding rules:** scores round to the nearest 0.5 (87.3 becomes 87.5), and the GPA is rounded to 2 decimals after `fn_student_average` has already rounded, and capped at 4.00.
- **Parameter modes and notation:** `p_min_graded` has a default but is followed by OUT parameters, so calls that use the default must pass the OUT parameters by name.
