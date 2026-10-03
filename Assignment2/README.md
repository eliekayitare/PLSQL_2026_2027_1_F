# Assignment 2: PL/SQL Fundamentals — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Course:** INSY 8311 – Database Development with PL/SQL
- **Branch:** `28820_lorie_altessa_uganje_assignment2`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer (the Oracle SQL Developer extension for VS Code also works)

## Files

| File | Description |
|---|---|
| `28820_Lorie_Altessa_UGANJE_Assignment2.sql` | All answers (Sections A–G), one commented block per task |
| `28820_Lorie_Altessa_UGANJE_Assignment2.pdf` | Report with every query/block and a screenshot of its output |
| `README.md` | This file — how to run the blocks |

## How to Run the PL/SQL Blocks

### Step 1 — Install the requirements
1. Install **Oracle Database 21c XE** and make sure the database service is running.
2. Install **Oracle SQL Developer** (or VS Code with the **Oracle SQL Developer extension**).

### Step 2 — Get the files
```bash
git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
cd PLSQL_2026_2027_1_F
git checkout 28820_lorie_altessa_uganje_assignment2
```
The SQL file is in the `Assignment2/` folder.

### Step 3 — Connect to the database
Create a new connection in SQL Developer with:

| Setting | Value |
|---|---|
| Hostname | `localhost` |
| Port | `1521` |
| Service name | `XEPDB1` |
| Username / Password | `lecturer` (the schema that owns the assignment tables) |

Click **Test**, then **Connect**.

### Step 4 — Check the tables exist (do this first)
The assignment file **does not create any tables**. It uses the same 5 tables as Assignment 1, created by the setup script provided with the course:

| Table | Used in |
|---|---|
| `STUDENTS` | C3, E3 |
| `COURSES` | A1, B1, B2, C2, E1 |
| `ENROLLMENTS` | C2, D1, E3 |
| `EMPLOYEES` | A1, B3, C1, D3, E2, F1, G1 |
| `DEPARTMENTS` | A1, D2, E2 |

Check that the tables are there:
```sql
SELECT COUNT(*) FROM students;     -- expected 50
SELECT COUNT(*) FROM employees;    -- expected 40
```

### Step 5 — Turn on server output
Every PL/SQL block prints its result with `DBMS_OUTPUT.PUT_LINE`, and nothing is shown unless server output is on. The first line of the file already does this:
```sql
SET SERVEROUTPUT ON;
```
Run it once per session before running any block.

### Step 6 — Open and run the assignment file
1. Open `Assignment2/28820_Lorie_Altessa_UGANJE_Assignment2.sql` in the SQL worksheet connected in Step 3.
2. Choose one of these:
   - **Run the whole file:** press **F5** (Run Script). All results appear in the Script Output tab.
   - **Run one task:** select the whole block, from `DECLARE` down to and including the closing `/`, then press **F5**. Section A and G1 are plain SQL queries, so for those you can put the cursor inside the query and press **Ctrl + Enter**.
3. Run the sections **in order (A → G)**. Each task is labelled in the file (for example, `TASK B2: SELECT INTO with %TYPE`).

### Step 7 — Data changes
None. Every task only **reads** data (`SELECT`, `SELECT INTO`, cursors). The file contains no `INSERT`, `UPDATE`, `DELETE`, `COMMIT` or DDL, so it is safe to run as many times as you like.

> **Note:** Assignment 1 Section E changes data (E2 raises Engineering salaries, E3 deletes rows). If it was run on the same schema, some figures here can differ from the sample output in the brief. Run the setup script again to reset the tables.

### Step 8 — Check your results
Your output should match the screenshots in the PDF report. Some quick consistency checks:

| Check | What should match |
|---|---|
| E2 vs A1(a) | E2's employee count and total salary bill equal the Computer Science row of A1(a) |
| G1 vs E2 | G1 returns the same totals, average, high/low earner counts and highest-paid employee as E2 |
| E1 | The loop stops at the first course that brings the total to 15 credits or more |
| A1(b) | Returns no rows if no department's salary bill is over its budget — this is correct, not an error |

<!--
  ============================================================
  WRITE THE SECTIONS BELOW YOURSELF, IN YOUR OWN WORDS.
  The brief says an AI-written README counts as an academic
  integrity violation, so these are only prompts. Delete every
  prompt (and this comment) once you have written your text.
  ============================================================
-->

## Approach

<!-- Prompts:
  - How did you work through the tasks (in order? section by section?)
  - How did you find the column names and data types (DESC? install guide?)
  - Why %TYPE / %ROWTYPE instead of typing VARCHAR2/NUMBER yourself?
  - Which loop style did you pick for E2 (cursor or collection) and why?
  - What pay-grade ranges did you choose in F1, and why those numbers?
-->

## Why joining EMPLOYEES and COURSES to DEPARTMENTS together gives wrong counts (A1)

<!-- Two or three sentences in your own words. Hint to think about:
  Computer Science has 15 employees and 10 courses. If both tables are
  joined to the department in one query, how many rows does Computer
  Science produce, and what happens to COUNT and SUM(salary)? -->

## How I Verified My Results

<!-- Prompts:
  - Did E2's totals match the Computer Science row of A1(a)? Write the numbers you saw.
  - Did G1 return the same figures as E2?
  - Did you check any results by hand (e.g. E1 credits 3+4+3+4+3, D1 score -> grade)?
  - Any number that differed from the sample in the brief, and why
    (e.g. data changed by Assignment 1's UPDATE/DELETE)?
-->

## Lessons Learned

<!-- What was new to you? e.g. SELECT INTO, printing a BOOLEAN,
  the difference between a CASE statement and a CASE expression,
  simple vs searched CASE, when a WHILE loop needs a FETCH before it starts. -->

## Challenges Faced

<!-- Real problems you hit while running the code: error messages
  (ORA-/PLS- numbers), output that looked wrong, formatting
  (TO_CHAR, RPAD), git/branch issues — and how you fixed each one. -->

## SQL (G1) vs PL/SQL (E2): Which I Would Use in Practice

<!-- Your opinion: which is shorter, faster, easier to maintain,
  and when would you still prefer the PL/SQL loop? -->
