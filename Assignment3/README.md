# INSY 8311 - Assignment 3: Cursors and Advanced Data Processing

HIRWA KAYIHURA Kevin 29019
KARURANGA DAVY Karl 29197
`29019_29197_assignment3`

## Folder contents

| File | Purpose |
|------|---------|
| `29019_29197_assignment3.sql` | All tasks (A1 to G1), each block starting with its comment header |
| `29019_29197_assignment3.pdf` | Report: every query and block, output screenshot, approach, lessons learned, challenges |
| `README.md` |  |

## How to run the .sql file

1. Make sure the lecturer schema is installed in the `XEPDB1` database (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments).
2. Connect as the **lecturer** user, for example in SQL*Plus:
   ```
   sqlplus lecturer/AUCA2025@localhost:1521/XEPDB1
   ```
   or open a connection to `XEPDB1` as `lecturer` in SQL Developer.
3. Turn on output (the script already starts with this line, but it is needed again if you paste blocks one by one):
   ```
   set serveroutput on
   ```
4. Run the whole script from the folder containing it:
   ```
   @29019_29197_assignment3.sql
   ```
   In SQL Developer use *Run Script* (F5) so that the blocks ending with `/` are executed and the output shows in the *Script Output* tab.
5. To test one task only, copy that task's block (from its `-- TASK` header down to the closing `/`, or the `;` for A1)
   and run it.
6. Tasks B1, B2 and F1 change data but all end with `rollback`, so the database is unchanged afterwards. No commit is needed.
   B2 has two runs (student 1050 with course 999, then with course 105) and E1 has four runs (`HONOURS`, `PROBATION`,
   `NEW_INTAKE` and an unknown value), each as its own block.

## Answers 

**A1 - how many students did the query return?**
28 students .

**A2 - why does this approach run one query per course, and which cursor would be more efficient?**
The numeric for loop only supplies a number, so the `select into` inside it is sent to the database once for every
course id (15 times), and each one needs a context switch between the PL/SQL and SQL engines. A single cursor
(a cursor for loop, or an explicit cursor, over one query that joins courses to enrollments and groups by course)
would read all courses in one pass and let the loop simply process the rows it returns.