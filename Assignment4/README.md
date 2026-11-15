# Assignment 4 -- The AUCA Registrar Module

**Student:** Inema Sentama Laure\
**Student ID:** 28954\
**Course:** INSY 8311 -- Database Development with PL/SQL

## 1. Introduction

This assignment is about building a Registrar Module for AUCA using
PL/SQL. The module uses stored functions and procedures to manage
student enrollment, record scores, calculate GPAs and keep a record of
the actions performed.

The main aim is to apply the university's rules when staff enroll
students or update their academic records. It also helps prevent
problems such as duplicate enrollment, enrolling students in full
courses and saving scores outside the allowed range.

I worked with the Oracle XEPDB1 database using the lecturer account.

## 2. Project Organisation

I divided the assignment into five SQL scripts and arranged them in the
order they should be executed:

-   `01_setup_and_baseline.sql` -- creates the `REGISTRAR_LOG` table and
    sequence, and contains the initial SQL queries.
-   `02_functions.sql` -- contains the helper functions for letter
    grades, student names, available seats, student averages and
    enrollment checks.
-   `03_procedures.sql` -- contains the procedures for logging actions,
    rounding scores, enrolling students, recording scores and
    recalculating GPAs.
-   `04_batch_and_reports.sql` -- contains the batch GPA recalculation
    and course report procedures.
-   `05_registration_day_test.sql` -- runs the registration day tests
    and checks the results.

The `README.md` explains the project, while the PDF report contains the
code and screenshots of the test output.

## 3. Approach and Design Decisions

I started with the setup script by creating the `REGISTRAR_LOG` table
and its sequence. I also used SQL queries to check course capacity,
compare stored GPAs with calculated GPAs and find students who were
still waiting for grades.

For the helper functions, I separated repeated tasks into small
functions. For example, `fn_letter_grade` converts a score into a letter
grade, while `fn_seats_left` checks how many places are still available
in a course. The `fn_can_enroll` function checks the enrollment rules in
the order given in the assignment.

I used `VARCHAR2` as the return type of `fn_can_enroll` instead of
`BOOLEAN` because the function needs to be called from a SQL `SELECT`
statement. PL/SQL `BOOLEAN` values cannot be returned and used directly
in a normal SQL query, while a text result such as `OK` or `COURSE FULL`
can be displayed in SQL.

For the procedures, I kept each task separate. `pr_log_action` handles
the log entries, and the other procedures call it when an action needs
to be recorded. I used the `IN`, `OUT` and `IN OUT` parameter modes
according to what each procedure needs to receive or return.

I also followed the rule that functions and procedures should not
contain `COMMIT` or `ROLLBACK`. The transaction is controlled by the
script that calls them. In the Registration Day test, the final
`ROLLBACK` is used so the test can be repeated without keeping the test
changes.

## 4. Testing

I used the Registration Day test script to check the main functions of
the module. The tests cover successful enrollment, rejected enrollment
requests, score updates, GPA recalculation, logging and the final
rollback.

The enrollment tests check cases such as a student who is already
enrolled, a student who is not active, a course that is full, an unknown
student and a course that does not exist.

The score tests check that a valid score is rounded to the nearest 0.5
and assigned the correct letter grade. They also check that an invalid
score and an enrollment ID that does not exist are rejected.

The GPA tests check the recalculation for students 1001 and 1010. I also
checked the log counts and confirmed whether the database objects were
valid.

**Actual testing results:** Add your own results from running
`05_registration_day_test.sql`. In particular, confirm the messages and
GPA values shown in your output, the log counts for each action, and
that the rollback leaves 75 enrollments and no test log rows. Do not
leave the expected results here if your actual output was different.

## 5. Lessons Learned

I learned how stored functions and procedures can be used to organise
database operations instead of writing separate SQL statements every
time. I also practised using different parameter modes, including `OUT`
and `IN OUT`.

The assignment helped me understand how to use cursors for processing
several records, how to reuse functions inside procedures and how to use
a logging table to keep track of changes. I also learned why it is
important to validate data before inserting or updating it.

## 6. Challenges

One of the main challenges was making sure that the functions and
procedures followed the exact parameter names, modes and order required
by the assignment. This is important because the lecturer's test script
will call the objects using those interfaces.

Another challenge was keeping the logic in one place. For example,
procedures that need to log an action must call `pr_log_action` instead
of inserting directly into the log table. The enrollment procedure also
needs to use `fn_can_enroll` so that the same rules are checked
consistently.

I also had to pay attention to transaction handling. The module should
not commit changes by itself because the Registration Day test needs to
roll back all its changes at the end.

**My specific errors or difficulties:** Add any errors you actually
encountered while creating or testing the scripts and briefly explain
how you solved them.

## 7. Improvements

I will continue practising stored procedures, functions, cursors and
parameter modes so I can write PL/SQL programs more confidently. I also
want to improve how I test database programs, especially when several
procedures depend on one another.

In future work, I will pay more attention to testing each object
separately before running the full integration test.
