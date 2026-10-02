# INSY 8311 – Database Development with PL/SQL

**Name:** Muyango Hirwa Herve
**ID:** 29276
**Branch:** 29276_muyango_hirwa_herve_assignment2
**Course:** INSY 8311 – Database Development with PL/SQL


## Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops)

## 1. Approach I Used

### Before Writing Any Code

For every task I first read the question carefully and wrote down, on paper, what the output should look like. After that I checked which table(s) I needed and which columns. I think this saved me time because I was not guessing while coding.

### Section A (SQL Recap)

- For A1(a) I used a `LEFT JOIN` from `departments` to `employees` so that a department with no employees would still show up. I used `NVL` so the totals show `0` instead of `NULL`.
- The number of courses is counted with a correlated subquery, because joining the `courses` table as well would have multiplied the rows and given a wrong salary total.
- For A1(b) I used `GROUP BY` with `HAVING SUM(salary) > budget`, because you cannot use `WHERE` on an aggregate.

### Section B (Variables and Types)

- I declared variables with `%TYPE` and `%ROWTYPE` instead of typing `VARCHAR2(100)`, so the variables always match the column. If the column size changes later, the code does not break.
- I used `SELECT ... INTO` to bring data from the tables into the variables, then `DBMS_OUTPUT.PUT_LINE` to display it.

### Section C (IF Statements)

- I used `IF / ELSIF / ELSE` and put the most specific conditions first. For the commission checker I used `NVL` when calculating earnings so a `NULL` commission does not make the whole answer `NULL`.
- For the age and years of service I used `MONTHS_BETWEEN(SYSDATE, date) / 12` and `TRUNC` to get complete years.

### Section D (CASE)

- I used a **simple CASE** when comparing one value to exact options (building codes) and a **searched CASE** when I needed ranges or `LIKE` (grades, budget status, job titles).
- In D1 I compared the stored grade with the computed grade to check that my CASE logic gives the same result as the database.

### Section E (Loops)

- **E1 (basic LOOP):** keeps adding courses until total credits reach 15, then uses `EXIT WHEN`.
- **E2 (WHILE loop):** uses an explicit cursor with `OPEN`, `FETCH`, `%FOUND` and `CLOSE`, so I could see how a cursor works step by step.
- **E3 (FOR loop):** loops from 1001 to 1010 and uses two CASE expressions per student, then a CASE statement to count each category.

### Section F and G

- F1 puts everything together: `%ROWTYPE`, `IF`, `CASE`, and a `FOR` loop over the department colleagues.
- G1 does the Computer Science summary in plain SQL, using `CASE` inside `SUM` to count high and low earners, and a subquery to get the highest paid employee.

## 2. Lessons Learned

- I learned how to declare and initialize variables inside the `DECLARE` section of a PL/SQL block.
- I learned how `%TYPE` can be used to give a variable the same data type as a table column.
- I learned how `%ROWTYPE` can store an entire row from a table.
- I learned how `IF`, `ELSIF`, and `ELSE` are used to make decisions in PL/SQL.
- I learned how `CASE` statements can be used to classify values into different categories.
- I learned how loops can repeatedly process database records until a condition is met.
- I learned how explicit cursors use `OPEN`, `FETCH`, and `CLOSE` to process query results.
- I learned how `DBMS_OUTPUT.PUT_LINE` is used to display results from PL/SQL blocks.
- I learned how SQL queries can be combined with PL/SQL variables and control structures to perform database calculations and generate reports.

## 3. Challenges Faced

One challenge was understanding the difference between normal SQL statements and PL/SQL anonymous blocks. I had to understand when to use `DECLARE`, `BEGIN`, and `END`.

Another challenge was working with `%TYPE` and `%ROWTYPE`, especially when retrieving values from the database using `SELECT ... INTO`.

I also found conditional statements challenging at first, particularly when several conditions had to be checked in the correct order. CASE statements required careful attention to the conditions and their ranges.

Working with loops and cursors was another challenge because the records have to be fetched and processed correctly. I also had to make sure that cursors were closed after processing.

Another challenge was the limited time available to complete the assignment. Because the time was limited, I ended up not understanding some concepts as well as I would have liked. Some of the concepts required more time, practice, and attention in order to understand them fully.


