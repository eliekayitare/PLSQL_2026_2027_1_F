Assignment 3: Cursors and Advanced Data Processing (Group Assignment)

Students: 
- Nyakare Shania | Id: 29700
- Uwase Cynthia | Id: 29582

Branch: 29700_29582_assignment3
Course: INSY 8311 - Database Development with PL/SQL

Overview:

The PL/SQL work carried out as part of Assignment 3 is included in this repository, and the SQL file shows how Oracle PL/SQL uses implicit and explicit cursors to process multiple rows efficiently.

The assignment covers:

- Recap of SQL ranking and PL/SQL loops without cursors
- Implicit cursors and their attributes (SQL%ROWCOUNT, SQL%FOUND, SQL%NOTFOUND)
- Explicit cursors with OPEN, FETCH, and CLOSE statements
- %ROWTYPE records and cursor attributes like %ISOPEN
- Cursor FOR loops and parameters
- Cursor variables (SYS_REFCURSOR) for multiple reports
- FOR UPDATE and WHERE CURRENT OF for row-level locking

Tables used:

The assignment uses these tables:

- STUDENTS
- COURSES
- ENROLLMENTS
- EMPLOYEES
- DEPARTMENTS

How to Run the SQL File

1. Open your dedicated assignment SQL file.
2. Make sure the correct database connection is selected.
3. Run SET SERVEROUTPUT ON; first, otherwise the PL/SQL blocks will not show any output.
4. Run the queries and blocks individually or run the complete script. Each PL/SQL block ends with a forward slash (/).
5. Check the output after each section.

Files :

- 29700_29582_assignment3.pdf - Complete report with screenshots of the outputs, how each task was solved, the challenges faced and the key takeaways.
- 29700_29582_assignment3.sql - Complete script containing the solutions for all sections of the assignment, with a comment header on every task.
- README.md - README with instructions on how to set up, run, and understand the assignment.

Testing Process:

We tested the queries and blocks in Oracle SQL Developer by running them section by section and checking the results. We verified that every block compiled and executed without errors against the database instance, and handled data manipulation tasks safely using ROLLBACK where required.

Content Breakdown:

- Section A: SQL ranking with RANK() and PL/SQL course fill rate calculation using SELECT INTO.
- Section B: Implicit cursor attributes including SQL%ROWCOUNT, SQL%FOUND, and SQL%NOTFOUND.
- Section C: Explicit cursors with OPEN, FETCH, CLOSE, %ROWTYPE, and %ISOPEN.
- Section D: Parameterized cursors and cursor FOR loops for course rosters and department salary comparisons.
- Section E: SYS_REFCURSOR variables powering three distinct student reports.
- Section F: Row-level locking and updating using FOR UPDATE and WHERE CURRENT OF.
- Section G: Comprehensive Computer Science course performance report combining outer and inner parameterized cursors.

Notes:

Data modification tasks (such as B1, B2, and F1) end with a ROLLBACK statement to ensure the database state remains untouched and consistent for subsequent tasks.