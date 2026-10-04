# Assignment 2: PL/SQL Fundamentals — Lorie Altessa UGANJE (28820)

- **Student:** UGANJE Lorie Altessa — 28820
- **Course:** INSY 8311 – Database Development with PL/SQL
- **Branch:** `28820_lorie_altessa_uganje_assignment2`
- **Database:** Oracle Database 21c XE (pluggable database `XEPDB1`), user `lecturer`
- **Tool:** Oracle SQL Developer (the Oracle SQL Developer extension for VS Code also works)

## Overview

`28820_Lorie_Altessa_UGANJE_Assignment2.sql` is an Oracle SQL / PL/SQL script built on the AUCA university schema from Assignment 1 (students, courses, enrollments, employees and departments). It covers core SQL aggregation and PL/SQL fundamentals: variables, `%TYPE` / `%ROWTYPE`, IF and CASE logic, loops, cursors and a combined report.

The script assumes the tables below already exist and contain data. It does not create tables or insert rows.

## Files

| File | Description |
|---|---|
| `28820_Lorie_Altessa_UGANJE_Assignment2.sql` | All answers (Sections A–G), one commented block per task |
| `28820_Lorie_Altessa_UGANJE_Assignment2.pdf` | Report with every query/block and a screenshot of its output |
| `README.md` | This file |

## Required Tables

| Table | Columns used by the script |
|---|---|
| `students` | student_id, first_name, last_name, date_of_birth, enrollment_date, gpa |
| `courses` | course_id, course_name, instructor, credits, max_students, department |
| `enrollments` | enrollment_id, student_id, course_id, score, grade |
| `employees` | employee_id, first_name, last_name, department, job_title, salary, commission_pct, hire_date |
| `departments` | department_id, department_name, location, budget |

Notes on the data:

- `commission_pct` is `NULL` for employees who do not earn a commission.
- `score` and `grade` can be `NULL` for enrollments that have not been graded yet.
- `employees.department` and `courses.department` hold the department **name**, which is how they link to `departments.department_name`.

## How to Run

1. Connect to `XEPDB1` as `lecturer` (hostname `localhost`, port `1521`) in SQL Developer.
2. Make sure the five tables above exist and have data (they are created by the setup script used in Assignment 1).
3. Get the file:
   ```bash
   git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
   cd PLSQL_2026_2027_1_F
   git checkout 28820_lorie_altessa_uganje_assignment2
   ```
4. Run the script:
   - **SQL Developer:** open `Assignment2/28820_Lorie_Altessa_UGANJE_Assignment2.sql` and press **F5** (Run Script).
   - **One task only:** select the block from `DECLARE` down to and including its closing `/`, then press **F5**.
   - **SQL\*Plus:** `@28820_Lorie_Altessa_UGANJE_Assignment2.sql`
5. `SET SERVEROUTPUT ON;` at the top of the file enables `DBMS_OUTPUT`, so each block prints its results.

## Contents

| Section | Topic | What it does |
|---|---|---|
| A1(a) | Aggregation | Per-department employee count, salary bill, average salary and course count |
| A1(b) | `HAVING` | Departments whose total salary bill is over budget |
| B1 | Variables | Course name and credits, a date and a boolean converted to text |
| B2 | `%TYPE` | Course details and a "limited seats" warning |
| B3 | `%ROWTYPE` | Employee profile with complete years worked |
| C1 | IF / ELSIF | Commission check and total potential earnings |
| C2 | IF / ELSIF | Course availability from current enrollment vs capacity |
| C3 | IF / ELSIF | Student age group and enrollment cohort |
| D1 | Searched `CASE` | Score to grade conversion, compared with the stored grade |
| D2 | Simple `CASE` | Department building code and budget status |
| D3 | `CASE` with `LIKE` | Job title rank and promotion eligibility |
| E1 | Basic `LOOP` | Tuition calculator that adds courses until 15 credits, using `EXIT WHEN` |
| E2 | `WHILE` + cursor | Computer Science salary report |
| E3 | `FOR` loop | Academic performance table for students 1001–1010, with tallies |
| F1 | Combined report | Employee profile report using several earlier techniques |
| G1 | Plain SQL | The E2 report rewritten as a single query |

## Things to Check Before Running

- **Row IDs:** several blocks look up fixed IDs (course 102, 103 and 110; employee 1, 5, 14 and 22; student 1020; enrollment 5; department `Computer Science`). If one of those rows is missing, you will get `ORA-01403: no data found`. Change the ID to one that exists.
- **Loop in E1:** this block reads courses starting at ID 101 and stops once 15 credits is reached, or at the last course. It needs consecutive course IDs, and will raise `NO_DATA_FOUND` if there is a gap.
- **Missing students in E3:** IDs between 1001 and 1010 that do not exist are skipped, not reported as errors.
- **Date logic:** ages and years of service (B3, C3, F1) are compared to today's date (`SYSDATE`), so results change over time.
- **Assignment 1 changes:** if Assignment 1 Section E (salary `UPDATE`, `DELETE`) was run on the same schema, some figures can differ from the sample output in the brief. Rerun the setup script to reset the tables.
- **No data changes:** the script only reads data. It has no `INSERT`, `UPDATE`, `DELETE`, `COMMIT` or DDL, so it is safe to run many times.
- **Currency:** amounts are labelled RWF in the output.

## Troubleshooting

| Problem | Likely cause |
|---|---|
| `ORA-00942: table or view does not exist` | A required table is missing, or you are connected as a different user than `lecturer` |
| `ORA-00904: invalid identifier` | A column name does not match the expected one |
| `ORA-01403: no data found` | A hard-coded ID does not exist in your data |
| No output printed | `SET SERVEROUTPUT ON;` was not run, or the client is not showing the output pane |
| A1(b) returns no rows | Not an error: no department's salary bill is over its budget |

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
