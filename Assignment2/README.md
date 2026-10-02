INSY 8311 – Assignment 2: PL/SQL Fundamentals

Student: Munyurangabo Manzi Sonny
ID: 20251SEN186
Branch: `20251SEN186_munyurangabo_manzi_sonny_assignment2`

Approach

I worked on the assignment section by section. After writing each block, I tested it in SQL Developer with `SET SERVEROUTPUT ON` before moving to the next task. I also committed my work as I completed the different tasks.

Section A – SQL Recap

For A1(a), I used a `LEFT JOIN` starting from `DEPARTMENTS` so that departments with no employees would still be shown. I used `NVL` to change `NULL` values to `0`.

For the course count, I used a correlated subquery. This helped me avoid getting incorrect results from joining employees and courses at the same time.

For A1(b), I used `GROUP BY` and `HAVING` to compare the total salary for each department with its budget.

Section B – Variables and Records

In this section, I used `%TYPE` variables together with `SELECT INTO`. I also used `%ROWTYPE` to store a complete employee record.

For the Boolean value, I used a `CASE` expression to convert it to text before displaying it because `DBMS_OUTPUT` cannot directly print a Boolean value.

Section C – IF Statements

I used `IF`, `ELSIF` and `ELSE` statements for the different conditions.

For C2, I checked the highest availability state first and then moved down to the lower states. This made sure that the percentage ranges were handled correctly without overlapping.

Section D – CASE Statements

I used a searched `CASE` for the score ranges in D1 and for job titles in D3.

For D2, I used a simple `CASE` to handle the building codes. I also used a `CASE` expression to determine the budget status.

Section E – Loops and Cursors

For E1, I used a basic `LOOP` with `EXIT WHEN`.

For E2, I used an explicit cursor together with a `WHILE` loop and `%FOUND`. I made sure to fetch the first row before entering the loop and fetch the next row at the end of each loop.

For E3, I used a numeric `FOR` loop and two `CASE` statements to handle the required conditions.

Section F – Employee Profile Report

For Section F, I put several PL/SQL concepts together in one block. I used `%ROWTYPE`, `IF`, `CASE` and a `FOR` loop to create the employee profile report.

Section G – SQL Verification

For Section G, I used one SQL query to reproduce the figures from E2. I used `COUNT(CASE ...)` for the totals and `KEEP (DENSE_RANK LAST ...)` to get the required values.

A1 – Why Joining EMPLOYEES and COURSES Together Can Give Wrong Counts

If I join `EMPLOYEES` and `COURSES` to `DEPARTMENTS` in the same query the rows can be multiplied.

For example, if one department has 5 employees and 3 courses, the join can produce 15 rows because each employee can be matched with each course.

Because of this, `COUNT` and `SUM` can give bigger numbers than the real values. An employee or course may be counted more than once.

I used a correlated subquery for the course count instead. This keeps the employee calculations separate and gives the correct results.

Lessons Learned:

`%TYPE` and `%ROWTYPE` make PL/SQL variables follow the table structure. This is useful because the code can stay consistent if a column definition changes.
`CASE` conditions are checked in order and the first matching condition is used. Because of this, the order of the conditions matters.
When using a `WHILE` loop with a cursor, the first `FETCH` needs to happen before the loop. Another `FETCH` is then needed at the end of each loop to move to the next row.
SQL is useful for simple calculations such as totals and counts while PL/SQL is useful when I need more step-by-step logic conditions or loops.

Challenges I Faced:

Handling the percentage ranges in C2, especially deciding how to handle the boundaries at exactly 50% and 80%.
Finding a simple way to display a Boolean value using `DBMS_OUTPUT`.
Making sure the E2 totals matched the Computer Science results from A1(a).
Following the Git rules by working only on my own branch and making sure I did not push my work to `main`.

Final Note:

I tested the PL/SQL blocks in SQL Developer using the XEPDB1 schema while working through the assignment. The values that can be obtained from the database such as employee names, counts and totals are calculated using SQL rather than being manually entered. The IDs used in the tasks were kept as provided in the assignment.

All work for this assignment was done on my own branch:
`20251SEN186_munyurangabo_manzi_sonny_assignment2`
