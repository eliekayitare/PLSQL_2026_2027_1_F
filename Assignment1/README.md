# Assignment 1: SQL Mastery

INSY 8311 - Database Development with PL/SQL
Student: MUNANA Leslie
ID: 29638

## Files in this folder

- `29638_leslie_munana_assignment1.sql` - the queries for tasks A1 to F1, each with a comment above it
- `29638_leslie_munana_assignment1.pdf` - report (approach, what I learned, challenges, improvements)
- `README.md` - this file

## What I used

- Oracle Database XE with the pluggable database XEPDB1
- Oracle SQL Developer
- The five tables from the install guide, owned by the user `lecturer`: STUDENTS (50 rows), COURSES (15), ENROLLMENTS (75), EMPLOYEES (40) and DEPARTMENTS (6)

## Steps to run the queries

1. Open SQL Developer and create a new connection (green + icon) with:
   - Username: `lecturer` and the password you set for it
   - Hostname: `localhost`, Port: `1521`
   - Service name: `XEPDB1`
2. Click Test, then Connect.
3. Check the data is there by running `SELECT COUNT(*) FROM students;`. It should return 50.
4. Go to File > Open and choose `29638_leslie_munana_assignment1.sql`.
5. Run the queries one at a time: click inside a statement and press Ctrl+Enter. Results appear in the Query Result tab.
6. Run them in order, A1 to F1. Each query has a comment above it explaining what it does.

## Before I ran section E

Sections A to D only read data, so they are safe to repeat. Section E changes data:

- E1 adds the column `advisor_id` to STUDENTS. Running it a second time gives `ORA-01430: column being added already exists`, which is expected.
- E2 raises every Engineering salary by 5% each time it runs. Run it only once.
- E3 has two statements: a SELECT that previews the rows, then the DELETE. Run the SELECT first. The DELETE removes 5 enrollments.
- E4 creates the view `honor_roll`. Running it again is safe.
- F1 only reads data.
## My results (original data, before E2 and E3)

| Task | Rows returned |
|------|---------------|
| A1   | 25            |
| A2   | 5 |
| A3   | 50 |
| A4   | 25 |
| B1   | 6 |
| B2   | 15 |
| B3   | 5 |
| B4   | 50 |
| B5   | 1 |
| C1   | 75 |
| C2   | 15 |
| C3   | 40 |
| C4   | 0 |
| C5   | 6 |
| D1   | 10 |
| D2   | 9 |
| D3   | 5 |
| D4   | 0 |
| E1   | Table STUDENTS altered |
| E2   | 6 rows updated (Engineering total 418000 to 438900) |
| E3 preview | 5 |
| E3 delete | 5 rows deleted (ENROLLMENTS 75 to 70) |
| E4 | View HONOR_ROLL created, then 17 rows |
| F1 | 50 |

## Results that change after E2 and E3

E2 and E3 change data, so these results are different if the queries are run again afterwards:

the B2 counts drop by one for five courses (the row count stays 15), and D2 may change.

- B1: the Engineering average becomes 73150 (after the 5% raise)
- B4: 47 rows
- C1: 70 rows
- C4: 3 rows (Jack Anderson, Paul Thompson, Nick Roberts), because E3 deleted all their enrollments
- D1: 9 rows
- D3: Kyle Researcher's salary shows 89250

## Notes about my data

My DEPARTMENTS table has different data from the install guide (Physics, Human Resources, Business Administration, and no manager ids). Because of that, B1, C2 and C5 show NULL values for some rows: some departments have no employees, some courses have no matching department budget, and every manager shows as 'No Manager'.

## Verification queries I ran

- For A2 I ran `SELECT DISTINCT department FROM courses;` to confirm the exact department spelling stored.
- For C1 I compared its row count with `SELECT COUNT(*) FROM enrollments;`. Both gave 75, so the joins did not drop or duplicate rows.
- For E3 I ran the preview SELECT first (5 rows), then the DELETE removed 5. Afterwards C1 gave 70 rows and B4 gave 47.



