# Assignment 4 -- AUCA Registrar Module

**Student:** Inema Sentama Laure\
**Student ID:** 28954\
**Course:** INSY 8311 -- Database Development with PL/SQL

## 1. Introduction

In this assignment, I worked on a Registrar Module using PL/SQL. The
module is meant to help the Registrar's Office manage student
enrollment, scores and GPAs.

I used functions and procedures to check the enrollment rules, save
scores, calculate GPAs and record the actions in a log table. I did the
work using my Oracle XEPDB1 database and the lecturer account.

## 2. Project Organisation

I separated my work into five SQL files so that I could run them in the
required order.

-   `01_setup_and_baseline.sql` -- creates the log table and sequence
    and contains the starting SQL queries.
-   `02_functions.sql` -- contains the five helper functions.
-   `03_procedures.sql` -- contains the procedures for logging,
    enrolling students, recording scores and updating GPAs.
-   `04_batch_and_reports.sql` -- contains the batch GPA procedure and
    course report.
-   `05_registration_day_test.sql` -- contains the tests for the whole
    module.

I also included this README and the PDF report in the Assignment4
folder.

## 3. How I Did the Assignment

I started by creating the `REGISTRAR_LOG` table and its sequence. After
that, I wrote the SQL queries to check course capacity, student GPAs and
students who still had courses without grades.

Next, I created the helper functions. Each function does one job. For
example, `fn_letter_grade` gives a letter grade based on a score, and
`fn_seats_left` checks how many seats are remaining in a course. I used
`fn_can_enroll` to check whether a student is allowed to enroll before
the enrollment is inserted.

I made `fn_can_enroll` return `VARCHAR2` instead of `BOOLEAN` because I
needed to call it in a SQL `SELECT` statement. A PL/SQL BOOLEAN value
cannot be used directly as a return value in a normal SQL query.
Returning messages such as `OK`, `COURSE FULL` or `GPA TOO LOW` also
makes it easier to see why an enrollment was accepted or rejected.

After the functions, I worked on the procedures. I used `pr_log_action`
whenever an action needed to be saved in the log table. I also used the
parameter modes `IN`, `OUT` and `IN OUT` depending on whether a value
was being passed into a procedure or returned from it.

I kept COMMIT and ROLLBACK out of the functions and procedures. The
Registration Day test handles the transaction and ends with ROLLBACK so
that the test changes are not kept in the database.

## 4. Testing

I used `05_registration_day_test.sql` to test the module. The tests
include both successful and rejected enrollment requests.

I also tested recording scores, including a score that needs rounding, a
score above 100 and an enrollment ID that does not exist. The GPA
procedures were tested for students 1001 and 1010. Finally, I checked
the log table, the status of the database objects and the database after
the rollback.


## 5. What I Learned

From this assignment, I got more practice writing functions and
procedures in PL/SQL. I also understood better how `IN`, `OUT` and
`IN OUT` parameters work.

I learned how to use cursors to go through records, and how one function
or procedure can be called by another instead of writing the same code
again. I also understood why it is important to check information before
inserting or updating it in the database.

## 6. Challenges

One challenge was making sure that I used the correct parameter names
and modes because the lecturer's test script depends on them.

I also had to make sure that the procedures used the functions and other
procedures that I had already created. For example, the enrollment
procedure uses `fn_can_enroll`, and the other procedures use
`pr_log_action` when they need to record an action.

Another thing I had to pay attention to was the rollback. I needed to
make sure that the test changes would not remain in the database after
the test finished.


## 7. Improvements

I still need more practice with cursors and procedures that call other
procedures. I will also try to test each part separately before running
the full test script. This will make it easier to find and fix errors.
