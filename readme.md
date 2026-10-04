

**Student:** Cyuzuzo Lydivine | **ID:** 29670

## Approach

I put all the tasks in one SQL file. Each task has a header and comments that
explain the code. For Sections B to F, I used anonymous blocks and
`DBMS_OUTPUT.PUT_LINE`. I used `%TYPE` and `%ROWTYPE` for variables that hold
column values, and I used the exact construct that each task asks for (for
example a searched `CASE` in D1 and D3, and a `WHILE` loop in E2). I did not
type values that SQL can give me, for example I counted the enrollments with
`COUNT(*)`.

I ran each block with `SET SERVEROUTPUT ON`, took a screenshot of the output,
and checked that the result was correct for the data. I used the Computer
Science row of A1(a) to check E2. Both show 15 employees, a salary bill of
1,082,000 and an average of 72,133.33. My G1 query gives the same figures.

## Why joining EMPLOYEES and COURSES to DEPARTMENTS gives wrong counts

If I join both tables to `DEPARTMENTS` in the same query, each employee is
matched with every course in the same department. Computer Science has 15
employees and 10 courses, so I would get 150 rows, and `COUNT` and `SUM` would
be wrong because the same rows are repeated. For this reason, I used a
`LEFT JOIN` for the employees and a correlated subquery for the course count.

## Lessons learned

1. `%TYPE` and `%ROWTYPE` copy the data types from the table, so I do not need
   to guess them.
2. A simple `CASE` compares one value with fixed choices. A searched `CASE`
   tests conditions, and the `NULL` test must come first.
3. `SELECT INTO` needs exactly one row. Otherwise Oracle shows an error.
4. In `IF / ELSIF`, the first true condition wins, so the order is important.
5. One SQL query (G1) gives the same result as the whole `WHILE` loop (E2).
   In practice I would use SQL, because it is shorter and faster.

## Challenges

1. **Duplicate departments.** `DEPARTMENTS` had 12 rows instead of 6. A1(a)
   showed double numbers (30 employees), and D2 failed with `ORA-01422`. I
   deleted the extra rows and ran the tasks again. Then A1(a) matched E2.
2. **Missing enrollments.** `ENROLLMENTS` had 70 rows instead of 75. I found
   the missing IDs (8, 20, 26, 50 and 70) and inserted them again. This
   changed the results of C2 and E3.
3. **Wrong number format in E3.** E3 failed with `ORA-01481` because `'FM0.0#'`
   is not a valid format. I changed it to `'FM0.0'`.
4. **No output in B1.** The block ran, but nothing was printed, because
   `SET SERVEROUTPUT ON` was not active. I ran it with the block (Run Script,
   F5) and the output appeared.

*I used an AI assistant to help me understand some concepts and find the cause
of errors. I ran all the code myself in SQL Developer.*
