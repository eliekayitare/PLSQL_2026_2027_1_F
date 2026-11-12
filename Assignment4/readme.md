Assignment 4: Student Registration Module (PL/SQL)

NAMES: INGABIRE Urujeni Rena
ID: 20251SEN244
Course: Database Development with PL/SQL

This assignment was about building a course registration module in PL/SQL using the tables provided in the database. I created helper functions, core procedures, a batch procedure and a course report with cursors, and a registration day test. I did the work in Oracle SQL Developer, tested every part, checked the outputs, and took screenshots of my results. The test results and the explanation of any differences from the expected results are in the PDF report.

**Repository Structure**

**The repository contains the following files:**

01_setup_and_baseline.sql
02_Functions.sql
03_Procedures.sql
04_batch_and_reports.sql
05_registration_day_test.sql
Rena_INGABIRE_Urujeni_20251SEN244.pdf
readme.md

**How to Run the SQL Files**

**To run the SQL files in this assignment:**

Open Oracle SQL Developer.

Go to the Connections panel.

Connect to the Lecturer connection.

Click File in the Oracle SQL Developer toolbar.

Click Open File.

Open and run the files in this order: 01, 02, 03, 04 (each one should compile with no errors).

Open 05_registration_day_test.sql and run it with F5 (Run Script). It ends with a ROLLBACK, so it can be run again and give the same results.

**What I Learned**

Writing the business rules (R1 to R9) first and putting each one in a single place made the code easier to check and change.

Functions return a value and can be used inside a SELECT, while procedures do the work and give results back through OUT and IN OUT parameters.

The order of the checks in fn_can_enroll matters, because it stops at the first rule that fails.

Because the procedures never COMMIT or ROLLBACK (R9), the test can run everything in one transaction and end with a ROLLBACK.

I practised cursor FOR loops, explicit cursors (OPEN, FETCH, CLOSE), a cursor with a parameter, and positional and named notation.

Sending every log write through pr_log_action kept R8 consistent.

I should check the real column names of the tables before writing SQL.

**Challenges**

Some of the procedures were hard to think of and long to write, but it was fine as we kept going and realised things.

Some of my test results were different from the expected results, and I had to work out from the rules and the data why they were different.
