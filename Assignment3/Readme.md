# Assignment 3 – Cursors and Advanced Data Processing

**Course code:** INSY 8311 
**Course name: Database Development with PL/SQL    
**Names:-Uwamariya Henriette 29585 
        -Munana Leslie 29638

In this assignment, we practised using SQL queries and PL/SQL blocks to process data from the `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` tables. We worked with implicit cursor attributes, explicit cursors, cursor `FOR` loops, parameterised cursors, `SYS_REFCURSOR`, and `FOR UPDATE` with `WHERE CURRENT OF`

## what is required to run the code

- Oracle Database using the `XEPDB1` database/service and the assignment schema
- SQL Developer 
- The tables and sample data from the course installation/configuration guide.
- `DBMS_OUTPUT` enabled to view the output from PL/SQL blocks.

## How to Run the SQL File

1. Open SQL Developer and connect to the database/schema configured in the installation guide.
2. Open the assignment `.sql` file.
3. Run `SET SERVEROUTPUT ON` first so the output from `DBMS_OUTPUT.PUT_LINE` is displayed.
4. Execute the script from the beginning in order. 
5. Check the output after each task and compare it with the screenshots in our report.
6. Tasks B1, B2, and F1 make temporary data changes and use `ROLLBACK` so the changes are not kept in the database.

## Tasks we worked on

### Section A – Recap of Previous Chapters

- **A1: SQL with `RANK()`:** We joined students with their enrollments, counted graded courses, calculated average and highest scores, filtered students with an average score of at least 85, and ranked them by average score. The query returned 28 students
- **A2: Fill rate per course:** We used `FOR` loop for course IDs 101–115, `SELECT INTO` statements to get course details and enrollment counts, a `CASE` expression to label demand, and `IF` statements to count each label. This runs two queries for each course. A cursor over a query joining the course details and enrollment counts could process the same information more efficiently.

### Section B – Implicit Cursors

- **B1:** We updated graded enrollments in Mathematics courses and checked `SQL%FOUND` and `SQL%ROWCOUNT` immediately after the update. We then used `ROLLBACK`.
- **B2:** We tested `SQL%NOTFOUND` with student 1050 and course 999, and again with student 1050 and course 105. Both runs end with `ROLLBACK`. The first test reported that no matching enrollment was found; the second reported that the enrollment was removed.

### Section C – Explicit Cursors and Cursor Attributes

- **C1:** We used an explicit cursor with `OPEN`, `FETCH`, `EXIT WHEN ...%NOTFOUND`, and `CLOSE` to list students enrolled on 1 September 2024. A `%ROWTYPE` record stores each fetched row, and the count and average GPA are calculated inside the loop
- **C2:** We used `%ISOPEN` before opening the cursor, after opening it, and after closing it. `%ROWCOUNT` numbers the fetched rows and stops the loop after the top five earners.

### Section D – Cursor `FOR` Loops and Parameterised Cursors

- **D1:** We used a parameterised cursor to print rosters for courses 101, 103, and 110, including grades, ungraded students, counts, and average graded scores.
- **D2:** We processed departments and used a two-parameter cursor to list employees earning more than their department's average salary. We also counted the employees listed.

### Section E – Cursor Variables

- **E1:** We used a `SYS_REFCURSOR` for the `HONOURS`, `PROBATION`, and `NEW_INTAKE` reports. The same fetch loop handles each report, while an unknown report type displays a message without opening the cursor

### Section F – `FOR UPDATE` and `WHERE CURRENT OF`

- **F1:** We applied the approved three-point curve to eligible graded enrollments in course 101, recalculated the letter grades, and used `WHERE CURRENT OF` to update the current row. We rolled back the changes afterwards

### Section G – Combined Challenge

- **G1:** We generated a Computer Science course performance report using an explicit outer cursor and a parameterised inner cursor. The block calculates course statistics inside the loops, identifies students below each course average, labels course performance, and prints a final summary.


*** The report contains our task explanations and screenshots of the outputs***



