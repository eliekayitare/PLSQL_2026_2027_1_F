# assignment 4 — auca registrar module

**student:** davy karl karuranga  
**student id:** 29197  
**course:** insy 8311 — database development with pl/sql

## project overview

The AUCA Registrar Module is a database project that handles course enrollment, student scores, and GPA updates using SQL and PL/SQL. It works with the existing `students`, `courses`, `enrollments`, `employees`, and `departments` tables and introduces a `registrar_log` table. Its main goal is to make the registrar's tasks more consistent by checking the rules before changes are made and recording important actions.

## project files

| file | purpose |
| --- | --- |
| `01_setup_and_baseline.sql` | creates the log table and sequence and runs three queries to check the starting data |
| `02_functions.sql` | defines five functions for letter grades, student names, available seats, averages, and enrollment checks |
| `03_procedures.sql` | defines procedures for logging, rounding, enrollment, score recording, and GPA updates |
| `04_batch_and_reports.sql` | handles GPA recalculation for multiple students and course reports using cursors |
| `05_registration_day_test.sql` | tests the module's main operations and uses `rollback` to undo the test transaction |

## how to run

The SQL files can be edited in VS Code, then opened in Oracle SQL Developer with the `lecturer` connection to `XEPDB1`. Run the files in number order using **F5 (Run Script)**. Check the output and any compilation errors after each file. The table and sequence in the first script only need to be created once, so running those `create` statements again can produce an object-already-exists error. The last script is designed to finish with `rollback` so the registration-day simulation does not permanently change the test data.

## design choices

**Returning text from `fn_can_enroll`.** The function returns `varchar2` so it can provide `OK` or a clear reason such as `COURSE FULL` or `STUDENT NOT ACTIVE`. The assignment also requires the helper functions to work in SQL `select` statements. Text is suitable for that interface; whether SQL directly supports a `boolean` result depends on the Oracle version.

**Using separate helper functions.** Each function handles one job. For example, `fn_seats_left` calculates available places in a course. Other routines can call it instead of repeating the same calculation. Separating the tasks also makes errors easier to locate.

**Using one logging procedure.** `pr_log_action` provides a common way to write entries to `registrar_log`. The other procedures can call it to record successful actions, rejected requests, and changes to scores or GPAs.

**Keeping transactions under the caller's control.** The functions and procedures do not contain `commit` or `rollback`. This follows the assignment rules and allows the registration-day test to undo its changes at the end.

**Using cursors for reporting.** The batch GPA procedure uses a cursor loop to go through active students. The course report is designed with an outer cursor for courses and a parameterized inner cursor for enrollments, as required in Phase 3.

## database checks and results

The following results were confirmed in Oracle SQL Developer during Phase 0:

| check | confirmed result |
| --- | --- |
| existing tables | `students`, `courses`, `enrollments`, `employees`, and `departments` were found |
| database structure | 40 columns were returned across the five tables |
| log table | `registrar_log` appeared as `TABLE` with status `VALID` |
| log sequence | `registrar_log_seq` appeared as `SEQUENCE` with status `VALID` |
| students waiting for grades | four students were returned, each with one ungraded course: 1001 Alice Johnson, 1003 Carol White, 1007 Grace Wilson, and 1009 Ivy Taylor |

The screenshots reviewed so far do not establish the outputs of the capacity and GPA baseline queries or successful execution of Phases 1–4. The expected results in the assignment instructions are test targets, not confirmed database results.

## lessons learned

The setup checks show why it is important to inspect existing tables and columns before running new scripts. Queries against `user_tables` and `user_tab_columns` make it possible to check table names and column types. `user_objects` is useful for checking whether an object already exists and whether it is valid. The waiting-for-grades query also shows how `exists` and a subquery can find students who still have courses without scores.

The module is organized around reusable functions, procedures with `in`, `out`, and `in out` parameters, and cursors. The structure demonstrates the difference between a function that returns information and a procedure that carries out an action. The final transaction test is intended to check that changes can be rolled back without leaving test records behind.

## challenges and solutions

An **`ORA-00955`** error appeared while running the setup file because an object name was already in use. Instead of dropping anything, a query against `user_objects` was used to check the database. It showed that both `registrar_log` and `registrar_log_seq` already existed and were valid. The correct response was to avoid recreating those objects.

Another practical challenge was moving between VS Code and Oracle SQL Developer. VS Code was used to edit the files, while SQL Developer was needed to run queries against the database and inspect the output. Using F5 for a complete script and checking the Script Output panel helped distinguish the execution results from the editor text.

## testing and submission

The registration-day script is intended to test enrollment approvals and rejections, valid and invalid scores, GPA updates, logging, and rollback. The lecturer's expected results include returning to 75 enrollments and no test log rows after the rollback. Those final outcomes still need to be checked in the database before they can be reported as actual results in the PDF report.

Submit the `Assignment4` folder containing all five SQL files, this README, and the required PDF report. The dedicated branch name is `29197_davy_karuranga_assignment4`. Push it to the **class repository** only, not to `main` and not to a separate repository.
