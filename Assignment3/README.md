# INSY 8311 – Assignment 3: Cursors in PL/SQL

**Students:** Mpole Qketzia (ID 29027), Kamikazi Carmen Mignonne (ID 28848)

## How to run

1. Connect as `lecturer` to `XEPDB1` in SQL Developer (the lab schema from the setup guide must be loaded).
2. Open `29027_28848_assignment3.sql` and run it as a script (F5). The first statement is `SET SERVEROUTPUT ON`.
3. Read the output in the **Script Output** panel. Tasks B1, B2 and F1 change data but end with `ROLLBACK`, so the database is identical to the lab setup afterwards.

Task B2 appears as two blocks (student 1050 with course 999, then student 1050 with course 105), and task E1 appears as four blocks, one per report type (`HONOURS`, `PROBATION`, `NEW_INTAKE` and the unknown value `ARCHIVE`).

## A1 – Result

My query returned **28 students** (average score of 85 or above, ranked with `RANK()`). The rank is based on the average rounded to 1 decimal, the value that is displayed, so students with the same displayed average share a rank.

## A2 – Why this approach runs one query per course

The numeric `FOR` loop with `SELECT ... INTO` has to run its queries again on every iteration: for each of the 15 courses it sends one query for the course details and another for the enrollment count to the SQL engine, so 30 separate queries and 30 switches between PL/SQL and SQL. The more efficient alternative is a cursor `FOR` loop (Section D) over a single query that joins `COURSES` to `ENROLLMENTS` and uses `GROUP BY` to produce the enrolled count for all 15 courses in one pass, fetching the rows one by one from a single open cursor.

## Technique used for each task

Task: A1 
Technique: Plain SQL: join, `GROUP BY`, `HAVING`, `RANK() OVER` 
Task: A2  Numeric 
Technique: `FOR` loop, `SELECT INTO`, `%TYPE`, `CASE`, `IF` 
Task: B1
Technique: Implicit cursor: `SQL%FOUND`, `SQL%ROWCOUNT`, `ROLLBACK` 
Task: B2
Technique: Implicit cursor: `SQL%NOTFOUND`, `ROLLBACK` (two runs) 
Task: C1
Technique: Explicit cursor with `OPEN`, `FETCH`, `CLOSE` and `%ROWTYPE` 
Task: C2 
Technique: Cursor attributes `%ISOPEN`, `%ROWCOUNT`, `%NOTFOUND` 
Task: D1
Technique: Cursor `FOR` loop with one parameter 
Task: D2 
Technique: Outer cursor `FOR` loop and a two-parameter cursor 
Task: E1 
Technique: `SYS_REFCURSOR` opened for different queries (four runs) 
Task: F1 
Technique: `FOR UPDATE OF` and `UPDATE ... WHERE CURRENT OF` 
Task: G1 
Technique: Explicit outer cursor, parameterised inner cursor `FOR` loop, `CASE` 

## Notes

- Every explicit cursor that is opened is closed, and each one is also closed in the `EXCEPTION` section if it is still open when an error occurs.
- Every `FETCH` loop has an `EXIT WHEN cursor_name%NOTFOUND`.
- No figure is hardcoded: averages, counts and fill rates are all calculated. Only the IDs and names given in the task statements (courses 101, 103 and 110, student 1050, department names) are typed.
- In G1 the inner cursor is processed twice per course by a cursor `FOR` loop: the first pass computes the figures and the second lists the students below the course average, because the average is only known after the first pass. No separate aggregate query is used.