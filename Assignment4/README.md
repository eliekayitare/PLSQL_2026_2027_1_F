# AUCA Registrar Module – Assignment 4

**Student:** Munyurangabo Manzi Sonny
**Student ID:** 20251SEN186
**Course:** INSY 8311 – Database Development with PL/SQL
**Branch:** 20251SEN186_munyurangabo_manzi_sonny_assignment4

## 1. AI assistance

The lecturer allows AI-generated material as long as it is reviewed. The first drafts of the SQL scripts and of this README were produced with an AI assistant. I reviewed, ran and edited them. [Describe exactly what you changed, fixed or rewrote.] All test outputs, screenshots and the Actual result column come from my own runs in SQL Developer.

## 2. How the module is organised

| File | Phase | Points | Contents |
|---|---|---|---|
| 01_setup_and_baseline.sql | 0 | 10 | REGISTRAR_LOG table, REGISTRAR_LOG_SEQ, three baseline queries |
| 02_functions.sql | 1 | 20 | fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll |
| 03_procedures.sql | 2 | 30 | pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa |
| 04_batch_and_reports.sql | 3 | 20 | pr_recalculate_all_gpas (cursor FOR loop), pr_course_report (explicit cursors) |
| 05_registration_day_test.sql | 4 | 20 | Registration Day test: seven requests, scores, GPA, report, verification, rollback |

The scripts run in number order. Each one is self-contained: it creates its objects with CREATE OR REPLACE and ends its test blocks with ROLLBACK where the brief requires it.

## 3. Design decisions

**Standalone objects.** The brief forbids packages, so every function and procedure is standalone. Assignment 5 will move them into a package.

**One place for the rules.** fn_can_enroll checks R1 to R4 in the order the brief gives and returns the first failure. pr_enroll_student calls it and does not repeat its logic. Each rule therefore lives in one place.

**Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN.** A BOOLEAN can only say yes or no. The Registrar also needs the reason for a rejection, and both the message and the log use it. PL/SQL's BOOLEAN type has no SQL equivalent, so a BOOLEAN function cannot be called inside a SELECT. [Add the exact error you got when you tested this yourself.]

**Read-only functions.** The five functions contain no INSERT, UPDATE, DELETE, COMMIT or ROLLBACK (R9). That lets them be called from SQL statements safely.

**Rounding before grading.** pr_round_score runs before fn_letter_grade, so the rules are applied in the order R5 then R6. For example, a score of 89.8 rounds to 90.0 and receives an A.

**GPA.** fn_student_average returns the average of the graded scores to two decimal places. pr_recalculate_gpa divides that by 25, rounds to two decimals, caps the result at 4.00 and updates STUDENTS only when the value changes. A student with no graded course keeps the current GPA.

**Detecting a missing enrollment.** pr_record_score checks the score range first. For the enrollment ID it uses SQL%ROWCOUNT after the UPDATE, so an ID that does not exist is rejected without a separate query.

**Named and positional notation.** pr_recalculate_all_gpas is called with named OUT parameters in its default call. Its first positional parameter is the IN parameter with a default. Passing two positional arguments would put the output variable into the input parameter.

**Repeatable tests.** The test blocks in files 03, 04 and 05 end with ROLLBACK, so every run starts from the same data.

## 4. Test results

[Summarise the outcome of the Phase 4 test here after you have run it. Refer to the Actual result table in the report. Explain every difference from the expected results.]

## 5. Lessons learned

[Write this yourself, from your own experience of running and fixing the scripts.]

## 6. Challenges faced

[Write this yourself: the real errors you hit, what caused them and how you fixed them.]

## 7. How to run

1. Connect to XEPDB1 as the lecturer user.
2. Turn autocommit OFF in SQL Developer.
3. Run 01, 02, 03, 04 and 05 in that order with Run Script (F5).
4. Before running 05, confirm the enrollment count is 75.
