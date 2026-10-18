# PL/SQL Assignment – README

## 1. Assignment  Overview

This Assignment contains SQL and PL/SQL solutions for the database assignment.It cover aggregation and analytical functions, loops and conditional logic, SQL cursor attributes, explicit and parameterized cursors, SYS_REFCURSOR, row updates using FOR UPDATE and WHERE CURRENT OF, and a course performance report.

## 2. Requirements

Before running the queries, make sure you have:
- Access to an Oracle Database.
- Oracle SQL Developer or another Oracle-compatible SQL client.
These scripts use Oracle SQL and PL/SQL syntax. They will not run in MySQL or PostgreSQL without changes.

## 3. Database Setup
 Open Oracle SQL Developer and connect to your database.

## 4. How to Run the SQL Scripts
1. Download or clone the repository to your computer.
2. Open Oracle SQL Developer.
3. Connect to your Oracle database.
4. Choose File → Open and open the SQL file you want to run.
5. Select the correct database connection for the worksheet.
6. For PL/SQL blocks that print messages, open the DBMS Output panel and enable output for the active connection.
7. Run the script:
   - Press F5 (Run Script) for scripts containing SET SERVEROUTPUT ON, multiple statements, or a slash (/) after a PL/SQL block.
   - Use Ctrl+Enter (Run Statement) for a single SQL statement when appropriate.
8. Check the results in Script Output or  Query Result.
9. Repeat for each exercise file.

## 5. Suggested Execution Order
Run the exercises in assignment order:
1. A1 – Aggregation, analytical functions, and grouping.
2. A2 – Loops, conditional logic, and counters.
3. B1 – SQL%FOUND and SQL%ROWCOUNT.
4. B2 – SQL%NOTFOUND and SQL%ROWCOUNT.
5. C1 – Explicit cursor with OPEN, FETCH, CLOSE, and %ROWTYPE.
6. C2 – Cursor attributes.
7. D1 – Course roster using a parameterized cursor.
8. D2 – Employees above their department's average salary.
9. E1 – One SYS_REFCURSOR for multiple reports.
10. F1 – Score curve using FOR UPDATE and WHERE CURRENT OF.
11. G1 – Computer Science course performance report.

## 6. Important Notes About Data Changes
- Exercises using UPDATE or DELETE may change database records.
- If a script ends with ROLLBACK, its uncommitted changes are undone.
- If a script does not include ROLLBACK, review it before running it on important data.
- Whenever possible, use a practice or test database.
- Do not run destructive statements on production data.

## 7. Troubleshooting
- No output appears: Enable DBMS Output for the active connection and check whether SET SERVEROUTPUT ON is included.
- Table or column not found: Check table and column names against your database schema.
- PL/SQL syntax error: Run the entire block with F5 and ensure it ends with END; followed by / on a new line.
- No rows returned: Confirm that matching records exist and that the query conditions match the stored data.

## 8. Expected Results
Results depend on the data in your database. The scripts may display query results, messages, counts, student or course reports, and summary statistics.
