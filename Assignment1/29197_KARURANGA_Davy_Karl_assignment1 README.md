# SQL Assignment 1 — README

**File:** `29197_KARURANGA_Davy_Karl_assignment1.sql`
**Author:** Davy Karl Kararunga (Student ID: 29197)

This file contains answers to Sections A–F of the assignment (filtering, aggregation,
joins, subqueries, DDL/DML, and a bonus window-function query). The SQL uses Oracle
syntax (`TO_DATE`, `||` string concatenation, `DENSE_RANK() OVER (...)`), so it is
written to run on **Oracle Database** (e.g. via SQL*Plus, SQL Developer, or a
compatible tool such as DBeaver connected to an Oracle instance).

## 1. Prerequisites

- Access to an Oracle database (Oracle XE, Oracle Cloud Free Tier, or a university-
  provided instance all work).
- A SQL client such as:
  - **SQL Developer** (GUI, recommended for beginners), or
  - **SQL*Plus** (command line), or
  - **DBeaver** / **Toad**, configured with an Oracle JDBC connection.
- The following tables must already exist in the schema you connect to, since this
  script only *queries and modifies* them (it does not create them):
  - `students` (student_id, first_name, last_name, email, gpa, enrollment_date, ...)
  - `courses` (course_id, course_code, course_name, department, credits, instructor, ...)
  - `enrollments` (enrollment_id, student_id, course_id, grade, score, status, ...)
  - `employees` (employee_id, first_name, last_name, salary, department, manager_id, ...)
  - `departments` (department_name, budget, manager_id, ...)

  If these tables don't exist yet in your environment, create them (and load some
  sample rows) before running the script, otherwise the queries will fail with
  "table or view does not exist" errors.

## 2. Steps to Run

1. **Open your SQL client** and connect to your Oracle database using your
   username, password, host, port, and service name/SID.
2. **Open the script** `29197_KARURANGA_Davy_Karl_assignment1.sql` in the client
   (File → Open, or load it into a new SQL worksheet).
3. **Run it section by section rather than all at once**, since some statements
   depend on data existing from earlier steps and Section E contains data-changing
   statements you should review before executing:
   - Run **Section A–D** (SELECT-only queries) in any order — they are read-only and
     safe to run repeatedly.
   - Before running **Section E**, read the inline comments carefully:
     - `E1` adds a new column (`advisor_id`) with a foreign key to `employees`. Only
       run this once — running it twice will raise a "column already exists" error.
     - `E2` updates salaries (`+5%` for the Engineering department). This changes
       data permanently once committed, so run it only if you intend to modify the
       table (consider taking a backup or working in a test schema).
     - `E3` first **previews** the rows that will be deleted with a `SELECT`, then
       runs the matching `DELETE`. Always check the `SELECT` output before running
       the `DELETE` statement that follows it.
     - `E4` creates a view (`honor_roll`). If the view already exists from a
       previous run, either drop it first (`DROP VIEW honor_roll;`) or use
       `CREATE OR REPLACE VIEW` instead.
   - Run **Section F** (the bonus window-function query) last it is read-only.
4. **Commit your changes** after running Section E, if your client doesn't auto-commit:
   ```sql
   COMMIT;
   ```
   (Or `ROLLBACK;` if you want to undo the UPDATE/DELETE while testing.)
5. **Review the output** of each query in your client's results grid/console to
   confirm it matches the explanation comment above it in the script.

## 3. Tips

- Each query block in the script is labelled (`-- A1:`, `-- B2:`, etc.) and followed
  by a short explanation comment — use these labels to locate/re-run a specific
  question during grading or review.
- If you're working in a shared or graded schema, it's a good idea to run Sections
  A–D and F first (safe, read-only) and only run Section E in a sandbox/test schema,
  since it alters the schema and modifies/deletes data.
- To reset your environment after testing Section E, restore the `employees` and
  `enrollments` tables from a backup, or re-run your table-creation/seed scripts if
  you have them.

## 4. Related Files

- `29197_KARURANGA_Davy_Karl_assignment1.pdf`  a short reflection report covering the approach
  used for each question, what was learned, challenges faced, and what could be
  improved with more time.
