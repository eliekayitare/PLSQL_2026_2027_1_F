# Assignment 3: Cursors and Advanced Data Processing

- **Group:** Lorie Altessa UGANJE (28820) and INEMA SENTAMA Laure (28954)
- **Course:** INSY 8311 – Database Development with PL/SQL
- **Branch:** `28820_28954_assignment3`
- **Database:** Oracle Database 21c XE, pluggable database `XEPDB1`, user `lecturer`
- **Tool:** Oracle SQL Developer (SQL\*Plus also works)

## Files

| File | Description |
|---|---|
| `28820_28954_assignment3.sql` | All answers (Sections A–G), one commented block per task |
| `28820_28954_assignment3.pdf` | Report: every query/block, a screenshot of its output, approach, lessons and challenges |
| `README.md` | This file |

## Tables Used

| Table | Columns used |
|---|---|
| `students` | student_id, first_name, last_name, email, gpa, enrollment_date |
| `courses` | course_id, course_code, course_name, department, instructor, credits, max_students |
| `enrollments` | student_id, course_id, score, grade, status |
| `employees` | first_name, last_name, department, salary |
| `departments` | department_name |

`courses.department` and `employees.department` hold the department **name**, which is how they link to `departments.department_name`.

## How to Run the Script

1. Open SQL Developer and connect to `XEPDB1` as `lecturer` (host `localhost`, port `1521`, service name `XEPDB1`).
2. Check that the five tables exist and have data from the Assignment 1 setup script.
3. Get the file from the class repository:
   ```bash
   git clone https://github.com/eliekayitare/PLSQL_2026_2027_1_F.git
   cd PLSQL_2026_2027_1_F
   git checkout 28820_28954_assignment3
   ```
4. Open `Assignment3/28820_28954_assignment3.sql`.
5. Run the whole file with **F5** (Run Script). `SET SERVEROUTPUT ON;` at the top turns on `DBMS_OUTPUT`, so each block prints its result in the Script Output panel.
6. To run one task only, select that block from `DECLARE` (or `BEGIN`) down to and including its closing `/`, then press **F5**. Run `SET SERVEROUTPUT ON;` first if it is a new session.
7. In SQL\*Plus: `@28820_28954_assignment3.sql`.

The blocks that change data (B1, both B2 runs and F1) end with `ROLLBACK`, so running the file leaves the data exactly as it was. Running the whole script twice gives the same output both times.

## Task Answers Required in the README

**A1:** the query returned **28 students** with an average score of 85 or above (ranked from Opal Turner, 95.0, down to Amy King and Leo Jackson, tied at rank 27 with 85.0).

**A2:** [Rewrite in your own words. Points to cover: the FOR loop runs two SELECT INTO statements on every pass (one for the course row, one COUNT on enrollments), so 15 courses mean 30 separate trips to the SQL engine. One cursor whose query joins COURSES to ENROLLMENTS with GROUP BY returns all 15 rows in a single query, and a cursor FOR loop could then process those rows.]

## Notes on the Data

- On our database, ENROLLMENTS has **70 rows** (the brief says 75). All results above come from that data.
- The F1 example in the brief shows student 1040. In our data, student 1040 is not enrolled in course 101, so the curve changes students 1008 and 1046 instead.
- Some `courses.instructor` values contain a line-feed character between "Dr." and the surname. G1 replaces it with a space so each name prints on one line.
- E1 is the same block run four times, once for each value of `v_report` (`HONOURS`, `PROBATION`, `NEW_INTAKE`, and the unknown value `ALUMNI`), so each case has its own output.

## Testing Steps

[Describe what you did yourselves, for example: how you checked the A1 count against a manual query, what you checked after the ROLLBACK blocks, and anything that failed the first time and how you fixed it.]
