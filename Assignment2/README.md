## 1. The Approach

### Section A: SQL Recap
To build the department overview query, I used a `LEFT JOIN` between `DEPARTMENTS` and `EMPLOYEES` grouped by department name and location. I used a correlated subquery in the `SELECT` clause to fetch the course count per department.

**Why not join EMPLOYEES and COURSES to DEPARTMENTS in the same query?** Because each of those two tables has many rows per department, so joining both to `DEPARTMENTS` in one query multiplies the rows together and every count and sum is inflated. A department with 5 employees and 3 courses would produce 15 rows, so the employee count would read 15 instead of 5 and the salary bill would be counted three times over. Keeping the course total in a correlated subquery evaluates it once per department row and leaves the employee figures correct, which is why I kept the two separate.

### Sections B and C
I used dynamic data types (`%TYPE` and `%ROWTYPE`) to bind variables directly to table columns and ensure schema compatibility. To handle `NULL` values—especially for optional employee commissions—I applied the `NVL()` function. For boundary conditions such as enrollment capacities and age tiers, I structured strict `IF-ELSIF-ELSE` logical blocks.

In B1 the `BOOLEAN` flag cannot be passed straight to `DBMS_OUTPUT`, since `PUT_LINE` will not accept a BOOLEAN value. I evaluated the condition into the boolean variable first and then translated the result into the string `'TRUE'` or `'FALSE'` before printing.

For the capacity checks I ordered the `ELSIF` branches from the most open to the most restricted. That ordering is deliberate: once a range is matched, the remaining branches are skipped, so the wider bands have to be tested before the narrower ones or a nearly full course would be reported as merely "filling up".

### Section D
I used a **Simple CASE** statement in Task D2 when matching exact. I used **Searched CASE** statements in Tasks D1, D2, and D3 to evaluate range-based boolean expressions, budget funding levels, and job title hierarchy patterns using `LIKE`. Task D2 uses both forms — the Simple `CASE` to derive the building code from an exact department name, and the Searched `CASE` to derive the funding level from a budget range.

### Section E
Each loop served a distinct iteration scenario:
- **Basic LOOP:** Used with an explicit `EXIT WHEN` condition to accumulate tuition credits until a specific threshold was met.
- **WHILE Loop:** Used alongside an explicit cursor (`c_cs`) to manually fetch employee rows and process departmental metrics until `c_cs%FOUND`. Because the attribute is tested at the top of the loop, the exhaustion fetch raises `NO_DATA_FOUND`, so the loop is wrapped in an inner exception handler to let the report print.
- **FOR Loop:** Used a numeric `FOR` loop (`FOR st_id IN 1001..1010`) so the loop counter itself drove the `SELECT ... INTO` lookups, removing the need for an explicit cursor or manual `FETCH`. Inside each iteration I classified the student's GPA into an honor tier, tagged their course load, and incremented running counters for each honor band, so the summary tallies fell out of the loop automatically.

### Sections F and G
In Section F (Task F1), I integrated concepts from Sections B through E into a single cohesive script: fetching full record structures via `%ROWTYPE`, computing tenure and salary tiers with `CASE`, running a cursor `FOR` loop to compare departmental peer metrics, and outputting a formatted report. In Section G, I wrote a pure SQL equivalent using Common Table Expressions and a `CROSS JOIN` to verify that relational SQL aggregations yield identical output to PL/SQL procedural loops.

### Which approach I would use in practice
Comparing my E2 output side by side with G1, both produce the same figures. In practice I would reach for the **pure SQL version (G1)** whenever the requirement is only to *report* aggregates such as headcount, totals, and averages, because the database does the whole calculation in one pass and I avoid transferring every row into PL/SQL. The cost is that relational SQL cannot express the genuinely step-by-step logic that appears later in the assignment. Where a task needs row-by-row decisions, running totals, or multiple passes over the same data, I would use the **PL/SQL loop (E2)** instead. So the practical rule is: aggregate and report in SQL, and drop into PL/SQL only once the task needs procedural branching.

## 2. How I Tested

I verified my script results through cross-query reconciliation and boundary validation:
- **Task A1(a) vs. Task E2 / G1:** I cross-checked the total employee count, sum salary, and average salary produced by the PL/SQL `WHILE` loop (Task E2) and CTE query (Task G1) against the pure SQL department aggregation in Task A1(a) for Computer Science.
- **Task D1 Grade Check:** I tested edge scores (e.g., 90, 80, 70, and `NULL`) to verify that computed letter grades correctly matched or flagged discrepancies against stored table grades.
- **Task F1 Logic Validation:** I checked Tom Engineer's (employee_id 5) computed service status and proposed salary against his hire date and baseline salary to confirm the 10% raise condition triggered correctly, and confirmed Step 3 excluded him from his own colleague and higher-paid counts.
- **Boundary sweep on D1 and C2:** I stepped the score through 90, 80, 70, 60, below 60 and `NULL` to confirm each grade band boundary, and checked the enrolment bands at just under and just over each 50%/80% capacity threshold, since those are the two places where an off-by-one comparison would show up.

## 3. Lessons Learned

- Dynamic data binding with `%TYPE` and `%ROWTYPE` makes PL/SQL code resilient against database schema updates and type modifications.
- Combining multiple one-to-many child tables in a single SQL join causes row multiplication, which must be avoided using subqueries or procedural cursor iterations.
- `CASE` has two distinct forms and they are not interchangeable: a Simple `CASE` compares one expression for equality against a list of literals, while a Searched `CASE` evaluates independent conditions and is the only form that can test ranges or `LIKE` patterns. Choosing the wrong one is not a style issue, it changes what the code can express.
- Testing a `NULL`-heavy column needs care. Every comparison against `NULL` returns UNKNOWN rather than TRUE or FALSE, so a `CASE` on a nullable score silently falls through to the wrong branch unless the `NULL` case is tested first.
- Order of evaluation matters inside a single `IF`/`ELSIF` chain as well: testing `commission_pct IS NOT NULL` before `salary > 80000` keeps the two conditions independent and avoids an UNKNOWN result swallowing the branch.

## 4. Challenges Faced

- **Problem:** In Task E2, running the salary average calculation on an empty department result set risked triggering an unhandled divide-by-zero error (`ORA-01476`).  
  **Fix:** Added a conditional check (`IF v_headcount > 0 THEN...`) before performing division to ensure safe execution regardless of dataset contents.

- **Problem:** In Task E2, the `WHILE c_cs%FOUND` loop tests the cursor attribute at the *top* of each iteration, but the closing `FETCH c_cs INTO ...` raises `NO_DATA_FOUND` (`ORA-01403`) the moment the cursor is exhausted — before the condition is ever re-evaluated. The exception escaped unhandled, so `CLOSE c_cs` and the entire salary report below it were never reached.  
  **Fix:** Wrapped the loop in an inner block with a `WHEN NO_DATA_FOUND THEN NULL` handler, treating exhaustion as normal loop termination. This keeps the explicit-cursor structure the task requires while guaranteeing the report always prints.

- **Problem:** Several tasks select a single hardcoded row (`course_id = 110`, `student_id = 1020`, `employee_id = 22`, `enrollment_id = 5`). If any of those IDs are absent from the database, the `SELECT ... INTO` raises `ORA-01403` and aborts the whole script run, so every task after it would be skipped. Task E3 was the worst case: its `FOR st_id IN 1001..1010` loop would die partway through on the first missing student and lose the remaining iterations.  
  **Fix:** Added a `NO_DATA_FOUND` handler to all thirteen blocks. Each prints a clear "skipped" message naming the missing ID and lets the script continue. E1's loop now stops gracefully when it runs past the last `course_id`, and its final division is guarded, so the tally still prints even if no courses are found.

