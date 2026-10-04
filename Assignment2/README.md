# Library PL/SQL Practice Set

**Author:** Karuranga Davy Karl
**ID:** 29197

## Overview

`KARURANGA_Davy_Karl_29197_PL_SQL_assignment2.sql` is an Oracle SQL / PL/SQL script built around a small city library network. It revisits core SQL queries and PL/SQL programming: variables, decision logic, loops, cursors and a combined report.

The script assumes the tables below already exist and contain data. It does not create tables or insert rows.

## Required Tables

| Table | Columns |
|---|---|
| `branches` | branch_id, branch_name, city, annual_budget |
| `staff` | staff_id, first_name, last_name, branch_id, role_title, monthly_pay, bonus_rate, hire_date |
| `books` | book_id, title, author, genre, pages, copies_total, branch_id |
| `members` | member_id, full_name, birth_date, joined_on, fines_due |
| `loans` | loan_id, book_id, member_id, loan_date, due_date, returned_date, rating |

Notes on the data:

- `bonus_rate` is `NULL` for staff who are not on a bonus scheme.
- `returned_date` is `NULL` for loans that are still out.
- `rating` is 1 to 5, or `NULL` if the loan was not rated.

## How to Run

1. Connect to your Oracle database (SQL*Plus, SQL Developer, or another client).
2. Make sure the five tables above exist and have data.
3. Run the script:
   - **SQL*Plus:** `@KARURANGA_Davy_Karl_29197_PL_SQL_assignment2.sql`
   - **SQL Developer:** open the file and press **F5** (Run Script)
4. `SET SERVEROUTPUT ON;` at the top of the file enables `DBMS_OUTPUT`, so each block prints its results.

## Contents

| Section | Topic | What it does |
|---|---|---|
| 1A | Aggregation | Per-branch staff count, pay bill, average pay and titles held |
| 1B | `HAVING` | Branches whose yearly salary cost exceeds their budget |
| 2A | Variables | Plain variables, dates and a boolean converted to text |
| 2B | `%TYPE` | Book details and a low-stock note |
| 2C | `%ROWTYPE` | Staff profile with years of service |
| 3A | IF / ELSIF | Bonus eligibility check |
| 3B | IF / ELSIF | Book availability from copies on loan |
| 3C | IF / ELSIF | Member age group and join year |
| 4A | Searched `CASE` | Rating label and loan status (on time, late, overdue) |
| 4B | Simple `CASE` | Branch zone lookup and budget level |
| 4C | `CASE` with `LIKE` | Role grouping and pay-review flag |
| 5A | Basic `LOOP` | Build a reading list until 1000 pages, using `EXIT WHEN` |
| 5B | `WHILE` + cursor | Parameterized cursor for one branch's payroll summary |
| 5C | `FOR` loop | Member fines and activity labels, with tallies |
| 6 | Combined report | Full member activity report using several earlier techniques |
| 7 | Plain SQL | The 5B report rewritten as a single query |

## Things to Check Before Running

- **Row IDs:** several blocks look up fixed IDs (staff 1, 4 and 6; book 103; member 3 and 4; loan 6; branch name `Kimironko Branch`). If those rows are missing from your data, you will get `ORA-01403: no data found`. Change the IDs to ones that exist.
- **Loops in 5A:** this block reads books starting at ID 101 and stops once 1000 pages is reached. It needs consecutive book IDs, and will raise `NO_DATA_FOUND` if the total never reaches 1000 before the IDs run out.
- **Overdue logic:** overdue status compares `due_date` to today's date (`SYSDATE`), so results change over time.
- **Currency:** amounts are labelled RWF in the output.

## Troubleshooting

| Problem | Likely cause |
|---|---|
| `ORA-00942: table or view does not exist` | A required table is missing or named differently |
| `ORA-00904: invalid identifier` | A column name does not match the expected one |
| `ORA-01403: no data found` | A hard-coded ID does not exist in your data |
| No output printed | `SET SERVEROUTPUT ON;` was not run, or the client is not showing the output pane |