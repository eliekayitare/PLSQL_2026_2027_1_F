Assignment 2 - PL/SQL Fundamentals

Names: Ishimwe Ghislain
ID: 20251SEN170
INSY 8311 - Database Development with PL/SQL

Approach

Section A is plain SQL, so A1(a) uses a LEFT JOIN from departments to employees so departments with no employees still show up with 0, and a correlated subquery to count courses per department instead of joining courses directly. A1(b) reuses the same idea, grouping employees by department and using HAVING to keep only the departments where the salary total is bigger than the budget.

From Section B onward everything is an anonymous PL/SQL block. B1 to B3 are just about declaring variables the right way, using %TYPE and %ROWTYPE instead of guessing a data type, and printing a BOOLEAN by converting it to text first since DBMS_OUTPUT cannot print one directly.

C1 to C3 use IF/ELSIF/ELSE to pick one message out of several conditions, checked top to bottom so the first true one wins. D1 to D3 use CASE instead, either a searched CASE with its own condition per WHEN, or a simple CASE comparing one expression against fixed values.

E1 to E3 are the three loop types the task asked for: a basic LOOP with EXIT WHEN for E1, an explicit cursor with a WHILE loop for E2, and a numeric FOR loop for E3. F1 combines all of it into one block: %ROWTYPE for the profile, IF/ELSIF for the service status, CASE for the pay grade, and a FOR loop over the department to get the colleague count and highest salary. G1 goes back to plain SQL and reproduces the same figures as E2 in a single query, using COUNT(CASE WHEN ...) instead of IF counters and KEEP (DENSE_RANK LAST ORDER BY salary) to get the top earner's name without a subquery.

Why joining EMPLOYEES and COURSES to DEPARTMENTS in one query gives wrong counts: a department can have several employees and several courses at the same time, so joining both in the same query pairs every employee row with every course row for that department. A department with 5 employees and 3 courses would show 15 rows instead of 5 and 3, which inflates both the employee count and the salary total. Keeping the course count in a separate correlated subquery avoids that multiplication entirely.

What I learned

Declaring variables with %TYPE or %ROWTYPE instead of guessing the data type means the block still works even if a column's type changes later, since the variable just copies whatever the column is. I also learned that CASE inside PL/SQL comes in two different forms, the CASE statement (each branch ends with a semicolon, closes with END CASE) and the CASE expression (used inside an assignment or a PUT_LINE, returns a single value), and mixing up the two syntaxes is an easy way to get a compile error.

The explicit cursor in E2 also made it clearer how a WHILE loop is meant to work here: fetch once before the loop, keep looping while the last fetch actually found something, then fetch again at the end of every pass, or the loop either never runs or runs forever.

Challenges

The biggest one was realizing partway through that my Assignment 1 submission had changed the database Assignment 2 depends on. E3 from Assignment 1 deleted 5 enrollment rows, and E2 from Assignment 1 gave every Engineering employee a 5% raise. Assignment 2 expects the original 75 enrollments and the original salaries, so before starting the actual tasks I had to insert the 5 deleted enrollments back with their original IDs and reset the Engineering salaries to what they were before the raise. I checked this worked by counting enrollments (back to 75) and checking the Engineering total and average matched the numbers from my Assignment 1 B1 query before the raise.

A smaller challenge was in G1: my first version put a subquery for the highest-paid employee's name in the same SELECT as COUNT, SUM and AVG, which Oracle rejected with ORA-00937 (not a single-group group function). The fix was using MAX(...) KEEP (DENSE_RANK LAST ORDER BY salary) instead, which is itself a group function, so it can sit next to the other aggregates without needing a GROUP BY.

G1 vs E2

Both return the exact same numbers: 16 employees, 1,147,000 total, 71,687.5 average, 5 high earners, 4 low earners, and Amy Professor at 102,000 as the highest paid. G1 is a single statement that the database plans and executes as a whole, so it is shorter to write and there is less room for a mistake in the loop logic. E2 fetches and checks one row at a time, which only really pays off when the per-row logic is something a single SQL statement cannot express easily. For a report like this one, that is just totals and counts, I would use the plain SQL version in practice.
