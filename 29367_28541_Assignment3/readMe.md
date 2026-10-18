# Assignment 3: Oracle SQL and PL/SQL

**Authors:** Kenny NIYONSHUTI (29367) and Isingizwe Hugue Christopher (28541)  
**SQL file:** `29367_28541_Assignment3.sql`

## Overview

This assignment contains one SQL query and ten PL/SQL exercises covering aggregate reporting, implicit and explicit cursor attributes, parameterized cursors, reference cursors, and cursor-based updates. The exercises use an existing academic database; the supplied SQL file does not create tables or load sample data.

## Database requirements

Run the work in an Oracle Database environment that supports PL/SQL and `DBMS_OUTPUT`, using a client such as Oracle SQL Developer or SQLcl. Connect with an account that can read the tables below and update `ENROLLMENTS` for the demonstrations in B1, B2, and F1.

| Table | Data used by the assignment |
| --- | --- |
| `STUDENTS` | Student IDs, names, email addresses, GPAs, and enrollment dates |
| `COURSES` | Course IDs, codes, names, credits, capacity, department, and instructor |
| `ENROLLMENTS` | Student and course IDs, scores, grades, and status |
| `EMPLOYEES` | Employee IDs, names, department, and salary |
| `DEPARTMENTS` | Department names |

The results depend on the data and permissions in the connected database. No database version, host, service name, username, or password is specified by the SQL file; use the connection details supplied for your course environment.

## Tasks included

| Task | Purpose |
| --- | --- |
| A1 | Lists students with an average graded score of at least 85, including graded course count, highest score, and rank by average score. |
| A2 | Reports enrollment, capacity fill rate, and demand category for course IDs 101–115; then totals courses in each category. Low is below 20%, moderate is 20% to below 50%, and high is 50% or more. |
| B1 | Uses `SQL%ROWCOUNT` and `SQL%FOUND` after marking scored Mathematics enrollments as `Completed`. The block rolls back its update. |
| B2 | Uses `SQL%NOTFOUND` in two delete demonstrations for student 1050: course 999 and course 105. Each block rolls back its delete. |
| C1 | Uses an explicit cursor and `%ROWTYPE` to list students enrolled on 2024-09-01 and calculate their average GPA. |
| C2 | Demonstrates cursor `%ISOPEN`, `%NOTFOUND`, and `%ROWCOUNT` while fetching employees in descending salary order. |
| D1 | Uses a parameterized cursor to print rosters, graded counts, and average scores for courses 101, 103, and 110. |
| D2 | Lists employees earning more than their department's average salary and reports the total listed. |
| E1 | Uses one `SYS_REFCURSOR` for three selectable student reports: `HONOURS`, `PROBATION`, and `NEW_INTAKE`. |
| F1 | Adds three points, capped at 100, to graded scores below 80 in course 101; recalculates grades and rolls back the changes. |
| G1 | Reports performance for Computer Science courses, including score statistics, below-average students, and a final summary. |

## Running the exercises

1. Connect to the prepared Oracle database with a SQL client that supports PL/SQL script execution and `DBMS_OUTPUT`.
2. Open `29367_28541_Assignment3.sql`.
3. **Remove the literal Markdown fence lines** (lines beginning with three backticks, sometimes followed by `sql`) from a working copy of the SQL file before running it as a script. They are present in the supplied file and are not Oracle SQL or PL/SQL commands.
4. Enable `DBMS_OUTPUT` in the client. The PL/SQL sections also include `SET SERVEROUTPUT ON`.
5. Run A1 as a query, or run the cleaned file in script mode. In Oracle SQL Developer, **F5** runs the script. Review the query result for A1 and the script or `DBMS_OUTPUT` output for the remaining tasks.

The blocks end with `/`, which is the script command used to execute each PL/SQL block in SQL Developer and SQLcl. Running the complete file requires the referenced tables and columns to exist before execution.

## Important behavior and assumptions

- **A2** expects every course ID from 101 through 115 to exist and each `max_students` value to be greater than zero. A missing ID or zero capacity will cause the block to fail.
- **C2** fetches up to five employee rows, but its exit condition occurs before the fifth row is printed. When at least five employees exist, the display shows four employees while `Rows fetched` reports five.
- **E1** defaults to `HONOURS` (`gpa >= 3.7`). To run the other reports, change `v_report` to `PROBATION` (`gpa < 3.0`) or `NEW_INTAKE` (`enrollment_date >= DATE '2024-09-01'`) and rerun that block.
- **B1, B2, and F1** perform data changes for demonstration and issue `ROLLBACK` within their blocks. The rollback also undoes any earlier uncommitted changes in the same session, so use a clean session or commit unrelated work before running these examples.
- **G1** classifies a graded course as `Strong` for an average of at least 85, `Satisfactory` for at least 75 and below 85, or `Needs Attention` for below 75. Courses with no graded scores are labeled `No results yet`.
