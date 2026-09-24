INSY 8311 - Assignment 1: SQL Mastery

Student: Guy Nkubana
Student ID: 29056
Branch: `29056_guy_nkubana_assignment1`
File: `29056_guy_nkubana_assignment1.sql`

1) What This Is

A single `.sql` file containing all answers to Sections A-F (Filtering & Sorting,
Aggregation & Grouping, Joins, Subqueries, Data Definition & Manipulation, and the
Bonus window function task), run against the `STUDENTS`, `COURSES`, `ENROLLMENTS`,
`EMPLOYEES`, and `DEPARTMENTS` tables in the class schema. Every query is preceded
by a comment naming the task and explaining the approach used.

2) Prerequisites

- Oracle Database (XEPDB1), already set up with the class schema as described in
  the install/config guide (50 students, 15 courses, ~90 enrollments, 40
  employees, 6 departments).
- A SQL client such as SQL\Plus, SQL Developer, or VS Code with an
  Oracle extension .
- The lecturer user/schema, already populated with the `STUDENTS`, `COURSES`,
  `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` tables.
- The lecturer user must have the `CREATE VIEW` privilege (needed for task E4).
  If it's missing, connect as `SYSTEM` and run:
  ```sql
  GRANT CREATE VIEW TO lecturer;
  ```

3) How to Run

1. Clone the class repository and check out this branch:
   
   git clone <class-repo-url>
   cd <class-repo>
   git checkout 29056_guy_nkubana_assignment1
   

2.   Navigate to the assignment folder:  
   
   cd Assignment1
   

3.   Connect to the database as the `lecturer` user  , pointing at the `XEPDB1`
   pluggable database. For example, using SQL\*Plus:
   
   sqlplus lecturer/<password>@localhost:1521/XEPDB1
   
   Or open the connection in SQL Developer / VS Code using the same
   username, password, and `XEPDB1` service name.

4.   Run the script.   In SQL\*Plus or SQL Developer's worksheet:
   
   @29056_guy_nkubana_assignment1.sql
   
   (In SQL Developer you can also just open the file and click   Run Script  ,
   or select and run each labeled section - A, B, C, D, E, F - one at a time.)

5.   Review the output   in the results/script pane for each SELECT. DDL/DML
   statements (`ALTER TABLE`, `UPDATE`, `DELETE`, `CREATE VIEW`) will confirm
   success directly in the log.

4) Notes on Running It Safely

-   Section E   contains data-modifying statements:
  - `E2` updates salaries for the Engineering department.
  - `E3` first runs a `SELECT` to preview the rows that match the delete
    condition, then runs the matching `DELETE`. Run the `SELECT` first and
    check the output before letting the `DELETE` execute if you're running
    statements one at a time.
  - `E1` adds a new column (`advisor_id`) and a foreign key constraint to
    `STUDENTS`. If you re-run the script from the top a second time, this
    statement will fail on a second run since the column will already exist —
    drop it first if you need to re-run cleanly:
    
    ALTER TABLE students DROP CONSTRAINT fk_students_advisor;
    ALTER TABLE students DROP COLUMN advisor_id;
    
  - `E4` will similarly fail on a second run since the view already exists.
    Drop it first if needed:
    
    DROP VIEW honor_roll;
    
- If you only want read-only results (Sections A-D and F), you can run those
  sections independently without touching Section E at all.

5) File Structure


Assignment1/
|-- 29056_guy_nkubana_assignment1.sql   # all queries, commented by task
|-- 29056_guy_nkubana_assignment1.pdf   # report: approach, learnings, challenges
|__ readme.md                           # this file
