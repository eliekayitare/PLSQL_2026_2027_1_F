INSY 8311 - Assignment 2: PL/SQL Fundamentals

Student: Guy Nkubana
Student ID: 29056
Branch: `29056_guy_nkubana_assignment2`
File: `29056_guy_nkubana_assignment2.sql`

1) What This Is

A single `.sql` file containing all answers to Sections A-G (SQL Recap, Variables &
%TYPE/%ROWTYPE, IF/ELSIF/ELSE, CASE, Loops, the Combined Challenge, and a plain
SQL check at the end), run against the same `STUDENTS`, `COURSES`, `ENROLLMENTS`,
`EMPLOYEES`, and `DEPARTMENTS` tables from Assignment 1. Every block is preceded
by the required task header comment, and a comment underneath explaining the
approach used, same as Assignment 1.

2) Prerequisites

- Oracle Database (XEPDB1), the same class schema from Assignment 1, still
  populated with `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and
  `DEPARTMENTS` (50 students, 15 courses, 75 enrollments, 40 employees, 6
  departments).
- A SQL client such as SQL*Plus, SQL Developer, or VS Code with an Oracle
  extension.
- The lecturer user/schema already connected and working.
- `SERVEROUTPUT` support (no extra grant needed for this one, unlike the
  `CREATE VIEW` grant Assignment 1 needed for E4).

3) How to Run

1. Clone the class repository and check out this branch:

   git clone <class-repo-url>
   cd <class-repo>
   git checkout 29056_guy_nkubana_assignment2

2.   Navigate to the assignment folder:

   cd Assignment2

3.   Connect to the database as the `lecturer` user  , pointing at the `XEPDB1`
   pluggable database. For example, using SQL*Plus:

   sqlplus lecturer/<password>@localhost:1521/XEPDB1

   Or open the connection in SQL Developer / VS Code using the same
   username, password, and `XEPDB1` service name.

4.   Turn output on  , if it isn't already (the script does this itself on the
   first line, but worth knowing if you run blocks one at a time):

   SET SERVEROUTPUT ON SIZE UNLIMITED

5.   Run the script.   In SQL*Plus or SQL Developer's worksheet:

   @29056_guy_nkubana_assignment2.sql

   (In SQL Developer you can also just open the file and click   Run Script  ,
   or select and run each labeled block - A1, B1, B2, C1, etc - one at a time.)

6.   Review the output   in the Script Output / DBMS Output pane for each block.
   Sections A and G are plain SELECTs so their results show in the Query
   Result grid instead.

4) Notes on Running It Safely

- Nothing in this assignment alters the schema or the data (no ALTER TABLE,
  UPDATE, DELETE or CREATE VIEW like Assignment 1's Section E), so the whole
  script can be re-run from the top as many times as needed without cleanup.
- E2 opens an explicit cursor (`c_cs`) with a priming FETCH before the WHILE
  loop and a FETCH at the end of the loop body — if you copy just that block
  out to test it alone, keep both FETCH statements or it will either skip the
  first row or loop forever.
- A1(a) and E2's Computer Science totals and G1's totals should all agree. If
  you change any salary data between runs, re-run all three to re-check them
  against each other.
- If a block raises `ORA-01403: no data found`, double check the hardcoded id
  in that task (e.g. `course_id = 110`, `employee_id = 22`) actually exists in
  your data.

5) File Structure

Assignment2/
|-- 29056_guy_nkubana_assignment2.sql   # all queries and PL/SQL blocks, commented by task
|-- 29056_guy_nkubana_assignment2.pdf   # report: approach, learnings, challenges
|__ readme.md                           # this file