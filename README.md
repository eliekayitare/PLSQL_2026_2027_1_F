INSY 8311 - Assignment 3: Cursors

Students: Guy Nkubana (ID 29056) and Kalisa Jedidia (ID 29565)
Branch: `29056_29565_assignment3`
File: `29056_29565_assignment3.sql`

1) What This Is

A single `.sql` file containing the answers to Sections A-G (recap, implicit
cursors, explicit cursors and attributes, cursor FOR loops and parameters,
cursor variables, FOR UPDATE / WHERE CURRENT OF, and the combined Computer
Science report), run against the same `STUDENTS`, `COURSES`, `ENROLLMENTS`,
`EMPLOYEES`, and `DEPARTMENTS` tables from the earlier assignments. Every block
starts with the required task header comment, followed by comments explaining
the approach.

2) Prerequisites

- Oracle Database (XEPDB1) with the class schema from the install/config guide
  (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments).
- A SQL client such as SQL*Plus, SQL Developer, or VS Code with an Oracle
  extension.
- The `lecturer` user connected to `XEPDB1`.
- No extra grants are needed (no `CREATE VIEW` this time).

3) How to Run

1. Clone the class repository and check out this branch:

   git clone <class-repo-url>
   cd <class-repo>
   git checkout 29056_29565_assignment3

2. Navigate to the assignment folder:

   cd Assignment3

3. Connect to the database as the `lecturer` user, pointing at `XEPDB1`.
   For example, using SQL*Plus:

   sqlplus lecturer/<password>@localhost:1521/XEPDB1

4. Turn output on before running anything:

   SET SERVEROUTPUT ON SIZE UNLIMITED

5. Run the script:

   @29056_29565_assignment3.sql

   In SQL Developer you can also open the file and click Run Script, or
   select one block at a time (from its `-- TASK` header down to the `/`) and
   run just that block.

6. Read the results: A1 shows in the Query Result grid; every PL/SQL block
   prints through DBMS Output / Script Output.

7. For B2, the block has to be run twice: once with `v_course_id := 999` and
   once with `v_course_id := 105` (student 1050 both times). Change the value
   in the DECLARE section between runs.

8. For E1 (cursor variable), run the block four times, changing `v_report` to
   HONOURS, PROBATION, NEW_INTAKE and any other text.

4) Notes on Running It Safely

- B1, B2 and F1 change data but each ends with ROLLBACK, so the lab data
  stays the same. A COMMIT instead would have made the change permanent for
  every later task.
- Every explicit cursor must be closed. If you copy a block out to test it and
  it stops with an error, the cursor may stay open in that session; reconnect
  or rerun the block from the top.
- If a block raises `ORA-01403: no data found`, check that the id typed in the
  task (for example `course_id = 110`, `student_id = 1020`) exists in your data.
- `select * from departments;` and `select * from enrollments;` at the end of
  the .sql are only quick checks and can be removed before submitting.

5) Answers Required in This README

These two answers are asked for by the assignment. Write them in your own
words from your own results.

- A1: number of students the query returned: ____ (fill in after running it)
- A2: why the approach runs one query per course and which cursor from this
  assignment would do the same work more efficiently (2-3 sentences):
  ____ (write this yourself)

6) File Structure

Assignment3/
|-- 29056_29565_assignment3.sql   # all queries and PL/SQL blocks, commented by task
|-- 29056_29565_assignment3.pdf   # report: code, approach, screenshots, lessons, challenges
|__ README.md                     # this file
