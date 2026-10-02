# INSY 8311 – Assignment 2: PL/SQL Fundamentals

**Student:** Munyurangabo Manzi Sonny | **ID:** 20251SEN186
**Branch:** 20251SEN186_munyurangabo_manzi_sonny_assignment2

## Approach

I worked section by section and ran every block in SQL Developer (`SET SERVEROUTPUT ON`) against the XEPDB1 schema before moving on, committing after each task.

- **Section A (SQL recap):** a LEFT JOIN from DEPARTMENTS to EMPLOYEES so departments without staff still appear (NVL turns NULLs into 0), and a correlated subquery for the course count. A1(b) uses GROUP BY + HAVING to compare each department's salary bill with its budget.
- **Section B:** `%TYPE` variables with `SELECT INTO`, and an `employees%ROWTYPE` record for a full row. The BOOLEAN is converted to text with a CASE expression because `DBMS_OUTPUT` cannot print it.
- **Section C:** IF/ELSIF/ELSE chains. In C2 I check from the fullest state downwards so the percentage ranges never overlap or leave gaps.
- **Section D:** a searched CASE for score ranges (D1) and job titles (D3), a simple CASE for building codes (D2), and a CASE expression for the budget status.
- **Section E:** a basic LOOP with `EXIT WHEN` (E1), an explicit cursor with a WHILE loop on `%FOUND` (E2), and a numeric FOR loop with two CASE statements (E3).
- **Section F:** one block combining %ROWTYPE, IF, CASE, and a FOR loop to build the employee profile report.
- **Section G:** one plain SQL query using `COUNT(CASE ...)` and `KEEP (DENSE_RANK LAST ...)` to reproduce the E2 figures.

Nothing is hardcoded that SQL can derive (counts, totals, names come from queries); only the IDs given in the task statements are used as given.

## A1: why joining EMPLOYEES and COURSES to DEPARTMENTS together gives wrong counts

Joining both tables to DEPARTMENTS in one query pairs every employee of a department with every course of that department, so the rows multiply (for example 5 employees × 3 courses = 15 rows). COUNT and SUM then count each employee or course several times, which inflates the numbers. A correlated subquery calculates the course count separately, so the employee figures stay correct.

## Lessons learned

- `%TYPE` and `%ROWTYPE` keep variables in sync with the table definitions, so the code does not break if a column type changes.
- CASE statements evaluate in order and the first true branch wins, so the order of the conditions is part of the logic.
- With a WHILE loop on a cursor, the first FETCH must happen before the loop and the next FETCH at the end of each pass, otherwise the loop skips a row or never ends.
- SQL is better for plain aggregates, while PL/SQL is useful when row-by-row logic or decisions are needed.

## Challenges faced

*(Replace these with the real problems you hit; the points below are examples to edit.)*

- Handling the gaps in the C2 availability ranges, and deciding where the boundaries (exactly 50% and 80%) belong.
- Printing a BOOLEAN with DBMS_OUTPUT.
- Making the E2 totals agree with the Computer Science row of A1(a).
- Following the Git rules: working only on my own branch and never pushing to main.
