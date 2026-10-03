# PL/SQL Assignment: SQL Queries and PL/SQL Control Structures

**Student:** Kenny NIYONNSHUTI | **ID:** 29367
**Course:** INSY 8311, Database Development with PL/SQL
**University:** Adventist University of Central Africa (AUCA)

All code is in [`plsql_assignment.sql`](./plsql_assignment.sql). Every task header carries my name and ID.

## Contents

| Section | Tasks | Topic |
|---------|-------|-------|
| A | A1(a), A1(b) | Aggregate queries: joins, `GROUP BY`, `HAVING`, correlated subquery |
| B | B1 to B3 | Variables, `DBMS_OUTPUT`, `%TYPE`, `%ROWTYPE` |
| C | C1 to C3 | `IF / ELSIF / ELSE` decision logic |
| D | D1 to D3 | Simple and searched `CASE` |
| E | E1 to E3 | Basic `LOOP`, `WHILE` with an explicit cursor, numeric `FOR` |
| F | F1 | Combined employee profile report |
| G | G1 | Single-query summary using conditional aggregation |

## Approach

### Section A: Summary queries
- For **A1(a)** I used a `LEFT JOIN` from `departments` to `employees` so departments with no staff still appear. `NVL` turns the resulting `NULL` totals into 0. The course count comes from a correlated subquery, which avoids joining `courses` and inflating the employee counts.
- For **A1(b)** I used an inner `JOIN`, grouped by department and budget, and filtered with `HAVING SUM(E.salary) > D.budget`. `HAVING` is needed because the condition applies to an aggregate, which `WHERE` cannot filter.

### Section B: Variables and data types
- I started with hard-coded variables and a `BOOLEAN`, converting it to text with `IF` because `DBMS_OUTPUT` cannot print a `BOOLEAN` directly.
- In B2 and B3 I switched to `%TYPE` and `%ROWTYPE` so variables follow the table definitions automatically. `SELECT ... INTO` loads one row at a time.
- Years worked is `TRUNC(MONTHS_BETWEEN(SYSDATE, hire_date) / 12)`, so only complete years count.

### Section C: Conditional logic
- I retrieved the values first, then ordered the `IF / ELSIF` branches from most specific to most general so the right branch fires first.
- For commission, `NVL(commission_pct, 0)` makes the earnings formula safe, while the `IS NULL / IS NOT NULL` tests keep the original information for the branching.
- In C2, seat thresholds are computed as fractions of `max_students` (50%, 80%, 100%) instead of fixed numbers, so they work for any course size.
- In C3, the age tier and the cohort check are two separate `IF` blocks because they are independent questions.

### Section D: CASE
- D1 uses a **searched CASE** with a `NULL` check first, then compares the computed grade to the stored one.
- D2 uses a **simple CASE** for the building-code lookup (exact matches on department name) and a **searched CASE** for budget ranges.
- D3 uses a **CASE statement** (not an expression) because each branch sets two variables. `UPPER(...) LIKE '%...%'` makes the keyword matching case-insensitive.

### Section E: Loops
- **E1 (basic LOOP):** keep running totals, add the next course each pass, and `EXIT WHEN` total credits reach 15. Tuition is a `CONSTANT` of RWF 150,000 per credit.
- **E2 (WHILE):** the classic cursor pattern of `OPEN`, a first `FETCH`, then `WHILE cursor%FOUND`, with another `FETCH` at the bottom of the loop, and finally `CLOSE`. Totals, counters and the highest earner are updated inside the loop.
- **E3 (FOR):** a numeric `FOR` over student IDs 1001 to 1010. Two `CASE` expressions label each student, and a third `CASE` statement increments the matching counter for the summary.

### Section F: Putting it together
I built the report in four steps: **profile**, **salary analysis**, **department summary**, **report output**. Computing everything first and printing at the end kept the output block clean. The department step uses an implicit cursor `FOR` loop, which opens, fetches and closes automatically.

### Section G: One-query summary
I rebuilt the E2 report as a single `SELECT`. `SUM(CASE WHEN ... THEN 1 ELSE 0 END)` counts rows that meet a condition, and a subquery inside `MAX(CASE ...)` finds the name of the highest-paid employee.

## Lessons Learned

1. **`%TYPE` and `%ROWTYPE` save work and prevent bugs.** The code adapts if a column changes size or type.
2. **`WHERE` vs `HAVING`.** `WHERE` filters rows before grouping, `HAVING` filters groups after aggregation.
3. **`LEFT JOIN` vs `JOIN` changes the meaning of a report.** A department with no employees disappears with an inner join.
4. **`NULL` needs deliberate handling.** `NULL` in arithmetic gives `NULL`, and comparisons with `NULL` are never true, so `NVL` and `IS NULL` matter.
5. **Order of `IF / ELSIF` branches matters.** The first true branch wins, so specific conditions come first.
6. **Simple vs searched `CASE`.** Simple CASE matches one value against exact options, while searched CASE tests any condition, including ranges.
7. **Loop type should match the job.** Basic `LOOP` when the exit depends on a running total, `WHILE` with a cursor for unknown row counts, `FOR` for a known range.
8. **The cursor pattern is strict.** The second `FETCH` at the end of the `WHILE` body is what moves the loop forward, and `CLOSE` is needed to release the cursor.
9. **Conditional aggregation is powerful.** `SUM(CASE ...)` can replace several separate count queries.
10. **Comments explain *why*.** Writing a comment for each step forced me to understand what each statement does.

## Challenges Faced

- **Booleans and output.** `DBMS_OUTPUT.PUT_LINE` does not accept `BOOLEAN`, so I had to convert it with `IF`.
- **Cursor control flow.** Forgetting the second `FETCH` causes an infinite loop, and placing it before the `WHILE` check was easy to get wrong.
- **Multiple statements in a `CASE` branch.** Assigning two variables in one branch needed a `CASE` statement with `END CASE`, not a `CASE` expression.
- **Avoiding double counting.** Joining `courses` and `employees` together would multiply rows, so the course count had to be a correlated subquery.
- **Ambiguous tier boundaries.** In C2 and C3, deciding whether a limit was `<` or `<=` (for example, 80% full or age 25) took care.
- **Sequential IDs in E1.** Looping with `course_id + 1` assumes consecutive IDs and enough courses to reach 15 credits. A gap would raise `NO_DATA_FOUND`.
- **Number formatting.** Formats such as `'999,999'` must be wide enough for the value, otherwise Oracle prints `#######`.
- **Repeated years-of-service logic.** F1 keeps the decimal years (not truncated) so the thresholds of 2, 3 and 5 years are exact.

## How to Run

1. Open Oracle SQL Developer and connect to your schema (the `departments`, `employees`, `courses`, `students` and `enrollments` tables must exist).
2. Enable output with `SET SERVEROUTPUT ON;` (already the first line of the script).
3. Run the script as a whole, or run one task at a time. Each PL/SQL block ends with `/`.
